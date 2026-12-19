import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { taskpool } from '@kit.ArkTS'
import { MediaFileInput } from '../model/Models'
import { MediaFileAccess } from './MediaFileAccess'

export class MediaAppendResult {
  files: MediaFileInput[] = []
  skipped: number = 0
}

export function duplicateMediaNotice(skipped: number): string {
  if (skipped === 1) {
    return '这张照片或视频已经添加过了'
  }
  if (skipped > 1) {
    return `有 ${skipped} 项已经添加过，没有重复加入`
  }
  return ''
}

export function mediaMatches(left: MediaFileInput, right: MediaFileInput): boolean {
  if (left.sourceUri.length > 0 && left.sourceUri === right.sourceUri) {
    return true
  }
  if (left.contentDigest.length > 0 && left.contentDigest === right.contentDigest) {
    return true
  }
  return false
}

/** 把新选的照片接到已有列表后面，跳过相册地址或内容摘要相同的项。 */
export function appendUniqueMedia(existing: MediaFileInput[], incoming: MediaFileInput[], limit: number): MediaAppendResult {
  const result = new MediaAppendResult()
  const kept: MediaFileInput[] = []
  for (let i = 0; i < existing.length; i++) {
    kept.push(existing[i])
  }
  for (let i = 0; i < incoming.length; i++) {
    const next = incoming[i]
    let duplicate = false
    let shared = false
    for (let j = 0; j < kept.length; j++) {
      if (kept[j].cachePath === next.cachePath && next.cachePath.length > 0) {
        shared = true
        duplicate = true
        break
      }
      if (mediaMatches(kept[j], next)) {
        duplicate = true
      }
    }
    if (duplicate || kept.length >= limit) {
      if (!shared) {
        void MediaFileAccess.removePicked(next)
      }
      if (duplicate) {
        result.skipped += 1
      }
      continue
    }
    kept.push(next)
  }
  result.files = kept
  return result
}

@Concurrent
function digestTask(path: string): string {
  const file = fs.openSync(path, fs.OpenMode.READ_ONLY)
  try {
    const stat = fs.statSync(file.fd)
    const md = cryptoFramework.createMd('SHA256')
    const buf = new ArrayBuffer(256 * 1024)
    let remaining = stat.size
    while (remaining > 0) {
      const read = fs.readSync(file.fd, buf, { length: Math.min(remaining, buf.byteLength) })
      if (read <= 0) {
        throw new Error('媒体文件不完整，请重新选择')
      }
      md.updateSync({ data: new Uint8Array(buf, 0, read) })
      remaining -= read
    }
    const bytes = md.digestSync().data
    let out = ''
    for (let i = 0; i < bytes.length; i++) {
      out += bytes[i].toString(16).padStart(2, '0')
    }
    return out
  } finally {
    fs.closeSync(file)
  }
}

export async function sha256File(path: string): Promise<string> {
  try {
    return await taskpool.execute(digestTask, path) as string
  } catch (_e) {
    throw new Error('媒体文件校验失败，请重新选择')
  }
}
