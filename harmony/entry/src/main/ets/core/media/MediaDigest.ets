import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { MediaFileInput } from '../model/Models'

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
    if (kept.length >= limit) {
      break
    }
    const next = incoming[i]
    let duplicate = false
    for (let j = 0; j < kept.length; j++) {
      if (mediaMatches(kept[j], next)) {
        duplicate = true
        break
      }
    }
    if (duplicate) {
      result.skipped += 1
      continue
    }
    kept.push(next)
  }
  result.files = kept
  return result
}

export function sha256File(path: string): string {
  if (path.length === 0 || !fs.accessSync(path)) {
    return ''
  }
  let file: fs.File | null = null
  try {
    file = fs.openSync(path, fs.OpenMode.READ_ONLY)
    const stat = fs.statSync(file.fd)
    const md = cryptoFramework.createMd('SHA256')
    const chunk = 64 * 1024
    let remaining = stat.size
    while (remaining > 0) {
      const size = remaining > chunk ? chunk : remaining
      const buf = new ArrayBuffer(size)
      const read = fs.readSync(file.fd, buf)
      if (read <= 0) {
        break
      }
      md.updateSync({ data: new Uint8Array(buf) })
      remaining -= read
    }
    const out = md.digestSync()
    return toHex(out.data)
  } catch (_e) {
    return ''
  } finally {
    if (file !== null) {
      fs.closeSync(file)
    }
  }
}

function toHex(bytes: Uint8Array): string {
  let out = ''
  for (let i = 0; i < bytes.length; i++) {
    const hex = bytes[i].toString(16)
    out += hex.length === 1 ? `0${hex}` : hex
  }
  return out
}
