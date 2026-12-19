/**
 * 新建时光的一份本地草稿。文件放在 filesDir，下次打开创建页直接恢复。
 */
import { fileIo as fs } from '@kit.CoreFileKit'
import type { common } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import { MediaFileInput } from '../model/Models'
import { sha256File } from './MediaDigest'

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
  sourceUri: string
  contentDigest: string
}

export class TimelineDraftStore {
  private static busyIds: string[] = []

  static load(context: common.UIAbilityContext, userId: string): TimelineDraftSnapshot | null {
    TimelineDraftStore.reclaimIdle(context, userId)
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
      input.sourceUri = item.sourceUri || ''
      input.contentDigest = item.contentDigest && item.contentDigest.length > 0
        ? item.contentDigest
        : sha256File(path)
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
    TimelineDraftStore.ensureDir(dir)
    const items: DraftItemJson[] = []
    const keep: string[] = ['manifest.json']
    for (let i = 0; i < files.length; i++) {
      const source = files[i]
      const storedName = TimelineDraftStore.storedName(source, i)
      const dest = `${dir}/${storedName}`
      if (source.cachePath !== dest) {
        if (source.cachePath.length > 0 && fs.accessSync(source.cachePath)) {
          TimelineDraftStore.copyOver(source.cachePath, dest)
          source.cachePath = dest
        }
      }
      let previewName = ''
      if (source.previewPath.length > 0 && source.previewPath !== source.cachePath &&
        fs.accessSync(source.previewPath)) {
        previewName = `preview_${storedName}.jpg`
        const previewDest = `${dir}/${previewName}`
        if (source.previewPath !== previewDest) {
          TimelineDraftStore.copyOver(source.previewPath, previewDest)
          source.previewPath = previewDest
        }
        keep.push(previewName)
      }
      keep.push(storedName)
      const digest = source.contentDigest.length > 0 ? source.contentDigest : sha256File(dest)
      source.contentDigest = digest
      items.push({
        name: storedName,
        fileName: source.fileName,
        mimeType: source.mimeType,
        isVideo: source.isVideo,
        draftId: source.draftId.length > 0 ? source.draftId : storedName,
        previewName: previewName,
        sourceUri: source.sourceUri,
        contentDigest: digest,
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

  static adopt(context: common.UIAbilityContext, userId: string, jobId: string,
    files: MediaFileInput[]): boolean {
    const src = TimelineDraftStore.directory(context, userId)
    if (!fs.accessSync(`${src}/manifest.json`)) {
      return false
    }
    const dest = TimelineDraftStore.jobDirectory(context, userId, jobId)
    const parent = dest.substring(0, dest.lastIndexOf('/'))
    TimelineDraftStore.ensureDir(parent)
    fs.renameSync(src, dest)
    for (let i = 0; i < files.length; i++) {
      files[i].cachePath = TimelineDraftStore.retarget(files[i].cachePath, src, dest)
      files[i].previewPath = TimelineDraftStore.retarget(files[i].previewPath, src, dest)
    }
    TimelineDraftStore.busyIds.push(TimelineDraftStore.safeId(jobId))
    return true
  }

  static release(context: common.UIAbilityContext, userId: string, jobId: string): void {
    const safe = TimelineDraftStore.safeId(jobId)
    const kept: string[] = []
    for (let i = 0; i < TimelineDraftStore.busyIds.length; i++) {
      if (TimelineDraftStore.busyIds[i] !== safe) {
        kept.push(TimelineDraftStore.busyIds[i])
      }
    }
    TimelineDraftStore.busyIds = kept
    TimelineDraftStore.removeDir(TimelineDraftStore.jobDirectory(context, userId, jobId))
  }

  private static reclaimIdle(context: common.UIAbilityContext, userId: string): void {
    const draft = TimelineDraftStore.directory(context, userId)
    if (fs.accessSync(`${draft}/manifest.json`)) {
      return
    }
    const root = `${context.filesDir}/timeline-upload/${TimelineDraftStore.safeId(userId)}`
    let names: string[] = []
    try {
      names = fs.listFileSync(root)
    } catch (_e) {
      return
    }
    let newest = ''
    let newestTime = -1
    for (let i = 0; i < names.length; i++) {
      const name = names[i]
      if (TimelineDraftStore.busyIds.indexOf(name) >= 0) {
        continue
      }
      const dir = `${root}/${name}`
      if (!fs.accessSync(`${dir}/manifest.json`)) {
        continue
      }
      const stat = fs.statSync(dir)
      if (stat.mtime > newestTime) {
        newestTime = stat.mtime
        newest = dir
      }
    }
    if (newest.length === 0) {
      return
    }
    TimelineDraftStore.ensureDir(draft.substring(0, draft.lastIndexOf('/')))
    fs.renameSync(newest, draft)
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

  /** mkdirSync 在目录已存在时抛 13900015，选图后再次保存会因此崩溃。 */
  private static ensureDir(dir: string): void {
    if (fs.accessSync(dir)) {
      return
    }
    try {
      fs.mkdirSync(dir, true)
    } catch (e) {
      if (!fs.accessSync(dir)) {
        const message = e instanceof Error ? e.message : '无法创建草稿目录'
        throw new Error(message)
      }
    }
  }

  /** 目标已存在时先删再拷，避免第二次保存撞上 File exists。 */
  private static copyOver(src: string, dest: string): void {
    if (src === dest) {
      return
    }
    if (fs.accessSync(dest)) {
      fs.unlinkSync(dest)
    }
    fs.copyFileSync(src, dest)
  }

  private static directory(context: common.UIAbilityContext, userId: string): string {
    return `${context.filesDir}/timeline-draft/${TimelineDraftStore.safeId(userId)}`
  }

  private static jobDirectory(context: common.UIAbilityContext, userId: string, jobId: string): string {
    return `${context.filesDir}/timeline-upload/${TimelineDraftStore.safeId(userId)}/${TimelineDraftStore.safeId(jobId)}`
  }

  private static safeId(value: string): string {
    const safe = (value || 'local').replace(/[^\w\-]/g, '_').slice(0, 80)
    return safe.length > 0 ? safe : 'local'
  }

  private static retarget(path: string, from: string, to: string): string {
    if (path.startsWith(from)) {
      return `${to}${path.substring(from.length)}`
    }
    return path
  }

  private static removeDir(dir: string): void {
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
