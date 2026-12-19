import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { taskpool } from '@kit.ArkTS'
import { MediaFileInput } from '../model/Models'
import { MediaFileAccess } from './MediaFileAccess'

export class MediaAppendResult {
  files: MediaFileInput[] = []
  skipped: number = 0
  duplicateIds: string[] = []
}

export function duplicateMediaNotice(skipped: number): string {
  if (skipped > 0) {
    return `已过滤本次添加中重复的照片或视频（共${skipped}项）`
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
  const dupSet: Set<string> = new Set()
  for (let i = 0; i < existing.length; i++) {
    kept.push(existing[i])
  }
  for (let i = 0; i < incoming.length; i++) {
    const next = incoming[i]
    let duplicate = false
    let shared = false
    let matchedId = ''
    for (let j = 0; j < kept.length; j++) {
      if (kept[j].cachePath === next.cachePath && next.cachePath.length > 0) {
        shared = true
        duplicate = true
        matchedId = kept[j].draftId
        break
      }
      if (mediaMatches(kept[j], next)) {
        duplicate = true
        if (matchedId.length === 0) {
          matchedId = kept[j].draftId
        }
      }
    }
    if (duplicate || kept.length >= limit) {
      if (!shared) {
        void MediaFileAccess.removePicked(next)
      }
      if (duplicate) {
        result.skipped += 1
        if (matchedId.length > 0) {
          dupSet.add(matchedId)
        }
      }
      continue
    }
    kept.push(next)
  }
  result.files = kept
  dupSet.forEach((id: string) => result.duplicateIds.push(id))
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
