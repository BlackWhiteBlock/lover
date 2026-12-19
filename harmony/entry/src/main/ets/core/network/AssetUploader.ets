/**
 * Asset uploader — multipart to Qiniu or local storage.
 * Field layout mirrors Android AssetUploader.kt.
 */
import http from '@ohos.net.http'
import { fileIo as fs } from '@kit.CoreFileKit'
import { BackendException } from './NetworkErrors'
import type { TokenAssetResponse } from '../model/Models'

function safeFileName(name: string): string {
  const cleaned = name.replace(/[\r\n\"]/g, '_').trim()
  return cleaned.length > 0 ? cleaned : `upload_${Date.now()}`
}

function textField(name: string, value: string): http.MultiFormData {
  return { name: name, contentType: 'text/plain', data: value }
}

/**
 * Read uploadFields as string map.
 * Backend sends `{ key: objectKey }`; never an array of {key,value}.
 */
function fieldsMap(grant: TokenAssetResponse): Record<string, string> {
  const out: Record<string, string> = {}
  const raw = grant.uploadFields as Object
  if (!raw) {
    return out
  }
  const keys = Object.keys(raw)
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i]
    const v = (raw as Record<string, string>)[k]
    if (typeof v === 'string') {
      out[k] = v
    }
  }
  return out
}

function uploadErrorMessage(code: number, body: string, isVideo: boolean): string {
  if (code === 413) {
    return '上传被拒绝（413）：文件过大。若走服务器中转请把 Nginx client_max_body_size 调到 300m；也可压缩后再试'
  }
  try {
    const parsed = JSON.parse(body) as Record<string, Object>
    const errObj = parsed['error']
    let msg = ''
    if (typeof errObj === 'string') {
      msg = errObj
    } else if (errObj && typeof errObj === 'object') {
      const m = (errObj as Record<string, string>)['message']
      if (typeof m === 'string') {
        msg = m
      }
    }
    if (msg.length === 0 && typeof parsed['message'] === 'string') {
      msg = parsed['message'] as string
    }
    if (msg.length > 0) {
      const lower = msg.toLowerCase()
      if (lower.includes('size') || lower.includes('fsize')) {
        return isVideo ? '视频大小校验失败，请重试或换一段较短视频' : '图片大小校验失败，请重试或换一张图片'
      }
      if (lower.includes('mime')) {
        return isVideo ? '不支持该视频格式，请转换为常见 MP4 后再试' : '图片格式校验未通过，请换一张 JPG/PNG 照片后再试'
      }
      return msg
    }
  } catch (_e) {
    // ignore parse errors
  }
  return `媒体上传失败（${code}）`
}

export class AssetUploader {
  private generation: number = 0
  private active: Set<http.HttpRequest> = new Set<http.HttpRequest>()

  cancelAll(): void {
    this.generation++
    this.active.forEach((request: http.HttpRequest) => this.dispose(request))
    this.active.clear()
  }

  private dispose(request: http.HttpRequest): void {
    try { request.off('dataSendProgress') } catch (_e) { /* 可选监听 */ }
    try { request.destroy() } catch (_e) { console.warn('释放上传请求失败') }
  }

  /**
   * Upload a file to the storage backend.
   * Qiniu form order matches Android: token, key, extra fields, then file.
   */
  async upload(
    grant: TokenAssetResponse,
    fileName: string,
    fileData: ArrayBuffer,
    mimeType: string,
    onProgress?: (fraction: number) => void,
  ): Promise<void> {
    const file: http.MultiFormData = {
      name: 'file', remoteFileName: safeFileName(fileName), contentType: mimeType, data: fileData,
    }
    await this.doUpload(grant, file, onProgress)
  }

  async uploadPath(grant: TokenAssetResponse, fileName: string, path: string, mimeType: string,
    onBytes?: (fraction: number) => void): Promise<void> {
    const generation = this.generation
    try {
      const stat = await fs.stat(path)
      if (!stat.isFile() || stat.size <= 0) {
        throw new Error('文件为空')
      }
    } catch (_e) {
      throw new BackendException('UPLOAD_FILE_MISSING', '无法读取媒体文件，请重新选择')
    }
    if (generation !== this.generation) {
      throw new BackendException('SESSION_CHANGED', '登录状态已变更')
    }
    const file: http.MultiFormData = {
      name: 'file', remoteFileName: safeFileName(fileName), contentType: mimeType, filePath: path,
    }
    await this.doUpload(grant, file, onBytes)
  }

  private async doUpload(grant: TokenAssetResponse, file: http.MultiFormData,
    onProgress?: (fraction: number) => void): Promise<void> {
    const parts: http.MultiFormData[] = []
    const headerRecord: Record<string, string> = { 'Content-Type': 'multipart/form-data' }
    if (grant.provider === 'local') {
      headerRecord['Authorization'] = `Bearer ${grant.uploadToken}`
    } else if (grant.provider === 'qiniu') {
      // Android: token + key (+ other fields) then file
      parts.push(textField('token', grant.uploadToken))
      const map = fieldsMap(grant)
      const keyValue = (map['key'] && map['key'].length > 0) ? map['key'] : grant.objectKey
      parts.push(textField('key', keyValue))
      const names = Object.keys(map).sort()
      for (let i = 0; i < names.length; i++) {
        const name = names[i]
        if (name === 'token' || name === 'key' || name === 'file') {
          continue
        }
        parts.push(textField(name, map[name]))
      }
    } else {
      throw new BackendException('UNSUPPORTED_STORAGE_PROVIDER', `不支持的存储服务：${grant.provider}`)
    }

    parts.push(file)
    const isVideo = file.contentType.toLowerCase().startsWith('video')
    const httpRequest = http.createHttp()
    this.active.add(httpRequest)
    try {
      let lastSent = -1
      const progressListener = (info: http.DataSendProgressInfo): void => {
        if (!this.active.has(httpRequest) || onProgress === undefined || info.totalSize <= 0) {
          return
        }
        const fraction = Math.min(1, Math.max(0, info.sendSize / info.totalSize))
        if (fraction >= 1 || fraction - lastSent < 0.02) {
          return
        }
        lastSent = fraction
        onProgress(fraction)
      }
      if (onProgress !== undefined) {
        httpRequest.on('dataSendProgress', progressListener)
      }

      const response = await httpRequest.request(grant.uploadUrl, {
        method: http.RequestMethod.POST,
        header: headerRecord,
        multiFormDataList: parts,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 900000,
        readTimeout: 900000,
      })

      if (response.responseCode < 200 || response.responseCode >= 300) {
        const bodyText = typeof response.result === 'string' ? response.result : String(response.result ?? '')
        throw new BackendException('UPLOAD_FAILED', uploadErrorMessage(response.responseCode, bodyText, isVideo))
      }
      lastSent = 1
      if (onProgress !== undefined) {
        onProgress(1)
      }
    } catch (e) {
      if (e instanceof BackendException) {
        throw e
      }
      const msg = e instanceof Error ? e.message : String(e)
      throw new BackendException('UPLOAD_NETWORK_ERROR', `无法连接媒体存储服务（${msg}）`)
    } finally {
      if (this.active.delete(httpRequest)) {
        this.dispose(httpRequest)
      }
    }
  }
}
