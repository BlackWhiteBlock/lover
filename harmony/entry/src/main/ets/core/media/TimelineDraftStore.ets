/**
 * 新建时光的一份本地草稿。文件放在 filesDir，下次打开创建页直接恢复。
 */
import { fileIo as fs } from '@kit.CoreFileKit'
import type { common } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import { MediaFileInput } from '../model/Models'

const IMAGE_MAX = 30 * 1024 * 1024
const VIDEO_MAX = 200 * 1024 * 1024
const READ_MAX = 80 * 1024 * 1024

export class TimelineDraftSnapshot {
  caption: string = ''
  date: string = ''
  files: MediaFileInput[] = []
}

interface DraftItemJson {
  name: string
  fileName: string
  mimeType: string
  isVideo: boolean
  draftId: string
  previewName: string
}

export class TimelineDraftStore {
  static load(context: common.UIAbilityContext, userId: string): TimelineDraftSnapshot | null {
    const dir = TimelineDraftStore.directory(context, userId)
    const manifestPath = `${dir}/manifest.json`
    if (!fs.accessSync(manifestPath)) {
      return null
    }
    let text = ''
    let file: fs.File | null = null
    try {
      file = fs.openSync(manifestPath, fs.OpenMode.READ_ONLY)
      const stat = fs.statSync(file.fd)
      const buf = new ArrayBuffer(stat.size)
      fs.readSync(file.fd, buf)
      text = util.TextDecoder.create('utf-8', { ignoreBOM: true })
        .decodeToString(new Uint8Array(buf), { stream: false })
    } catch (_e) {
      return null
    } finally {
      if (file !== null) {
        fs.closeSync(file)
      }
    }
    let parsed: Record<string, Object> | null = null
    try {
      parsed = JSON.parse(text) as Record<string, Object>
    } catch (_e) {
      return null
    }
    const caption = `${parsed['caption'] ?? ''}`
    const date = `${parsed['date'] ?? ''}`
    const rawItems = parsed['items']
    const items: DraftItemJson[] = Array.isArray(rawItems) ? rawItems as DraftItemJson[] : []
    const files: MediaFileInput[] = []
    for (let i = 0; i < items.length; i++) {
      const item = items[i]
      if (!item.name || item.name.includes('/') || item.name.includes('..')) {
        continue
      }
      const path = `${dir}/${item.name}`
      if (!fs.accessSync(path)) {
        continue
      }
      const input = new MediaFileInput()
      input.fileName = item.fileName || item.name
      input.mimeType = item.mimeType || 'image/jpeg'
      input.isVideo = !!item.isVideo
      input.cachePath = path
      input.draftId = item.draftId || item.name
      const preview = item.previewName ? `${dir}/${item.previewName}` : ''
      input.previewPath = preview.length > 0 && fs.accessSync(preview) ? preview : path
      input.data = TimelineDraftStore.readBytes(path)
      files.push(input)
    }
    if (caption.trim().length === 0 && files.length === 0) {
      TimelineDraftStore.discard(context, userId)
      return null
    }
    const snapshot = new TimelineDraftSnapshot()
    snapshot.caption = caption
    snapshot.date = date
    snapshot.files = files
    return snapshot
  }

  static save(context: common.UIAbilityContext, userId: string, caption: string, date: string,
    files: MediaFileInput[]): void {
    const trimmed = caption.trim()
    if (trimmed.length === 0 && files.length === 0) {
      TimelineDraftStore.discard(context, userId)
      return
    }
    const dir = TimelineDraftStore.directory(context, userId)
    fs.mkdirSync(dir, true)
    const items: DraftItemJson[] = []
    const keep: string[] = ['manifest.json']
    for (let i = 0; i < files.length; i++) {
      const source = files[i]
      const storedName = TimelineDraftStore.storedName(source, i)
      const dest = `${dir}/${storedName}`
      if (source.cachePath !== dest) {
        if (source.cachePath.length > 0 && fs.accessSync(source.cachePath)) {
          fs.copyFileSync(source.cachePath, dest)
          source.cachePath = dest
        }
      }
      let previewName = ''
      if (source.previewPath.length > 0 && source.previewPath !== source.cachePath &&
        fs.accessSync(source.previewPath)) {
        previewName = `preview_${storedName}.jpg`
        const previewDest = `${dir}/${previewName}`
        if (source.previewPath !== previewDest) {
          fs.copyFileSync(source.previewPath, previewDest)
          source.previewPath = previewDest
        }
        keep.push(previewName)
      }
      keep.push(storedName)
      items.push({
        name: storedName,
        fileName: source.fileName,
        mimeType: source.mimeType,
        isVideo: source.isVideo,
        draftId: source.draftId.length > 0 ? source.draftId : storedName,
        previewName: previewName,
      })
    }
    try {
      const names = fs.listFileSync(dir)
      for (let i = 0; i < names.length; i++) {
        if (keep.indexOf(names[i]) < 0) {
          fs.unlinkSync(`${dir}/${names[i]}`)
        }
      }
    } catch (_e) {
      // directory may be new
    }
    const body = JSON.stringify({ caption: trimmed, date: date, items: items })
    const manifest = fs.openSync(`${dir}/manifest.json`, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC)
    try {
      fs.writeSync(manifest.fd, new util.TextEncoder().encodeInto(body).buffer)
    } finally {
      fs.closeSync(manifest)
    }
  }

  static discard(context: common.UIAbilityContext, userId: string): void {
    const dir = TimelineDraftStore.directory(context, userId)
    try {
      const names = fs.listFileSync(dir)
      for (let i = 0; i < names.length; i++) {
        fs.unlinkSync(`${dir}/${names[i]}`)
      }
      fs.rmdirSync(dir)
    } catch (_e) {
      // already gone
    }
  }

  static problem(file: MediaFileInput): string | null {
    let size = file.data.byteLength
    if (size <= 0 && file.cachePath.length > 0 && fs.accessSync(file.cachePath)) {
      const stat = fs.statSync(file.cachePath)
      size = stat.size
    }
    const limit = file.isVideo ? VIDEO_MAX : IMAGE_MAX
    if (size > limit) {
      return file.isVideo ? '视频不能超过 200 MB' : '图片不能超过 30 MB'
    }
    return null
  }

  private static storedName(file: MediaFileInput, index: number): string {
    const id = file.draftId.length > 0 ? file.draftId : `${index}`
    const safe = id.replace(/[^\w.\-]/g, '_').slice(0, 80)
    const ext = file.isVideo ? 'mp4' : 'jpg'
    return `${safe}.${ext}`
  }

  private static directory(context: common.UIAbilityContext, userId: string): string {
    const safe = (userId || 'local').replace(/[^\w\-]/g, '_').slice(0, 80)
    return `${context.filesDir}/timeline-draft/${safe.length > 0 ? safe : 'local'}`
  }

  private static readBytes(path: string): ArrayBuffer {
    let file: fs.File | null = null
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY)
      const stat = fs.statSync(file.fd)
      if (stat.size <= 0 || stat.size > READ_MAX) {
        return new ArrayBuffer(0)
      }
      const buf = new ArrayBuffer(stat.size)
      fs.readSync(file.fd, buf)
      return buf
    } catch (_e) {
      return new ArrayBuffer(0)
    } finally {
      if (file !== null) {
        fs.closeSync(file)
      }
    }
  }
}
