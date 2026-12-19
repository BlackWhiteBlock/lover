import { fileIo as fs } from '@kit.CoreFileKit'
import type { common } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import { MediaFileInput } from '../model/Models'
import { sha256File } from './MediaDigest'
import { ensureDirectory, exists, MediaFileAccess, mediaSizeProblem, removeTemp, writeNewFile } from './MediaFileAccess'
import { VideoThumb } from './VideoThumb'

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
  sizeBytes: number
}

interface Manifest {
  caption: string
  date: string
  items: DraftItemJson[]
  requestId?: string
}

function safeId(value: string): string {
  return (value || 'local').replace(/[^\w\-]/g, '_').slice(0, 80)
}

function validName(value: string): boolean {
  return !!value && /^[\w.\-]+$/.test(value) && value !== '.' && value !== '..' && value !== 'manifest.json'
}

async function readManifest(dir: string): Promise<Manifest | null> {
  const path = `${dir}/manifest.json`
  if (!(await exists(path))) {
    return null
  }
  try {
    if ((await fs.stat(path)).size > 1024 * 1024) {
      throw new Error('清单过大')
    }
    const doc = JSON.parse(await fs.readText(path)) as Manifest
    if (!Array.isArray(doc.items) || doc.items.length > 20 || typeof doc.caption !== 'string' ||
      typeof doc.date !== 'string' || (doc.requestId !== undefined && typeof doc.requestId !== 'string')) {
      throw new Error('清单格式错误')
    }
    for (const item of doc.items) {
      if (!validName(item.name) || (item.previewName && !validName(item.previewName))) {
        throw new Error('文件名无效')
      }
    }
    return doc
  } catch (_e) {
    throw new Error('无法读取上次草稿，请重试或放弃草稿')
  }
}

async function commitManifest(dir: string, doc: Manifest): Promise<void> {
  const temp = `${dir}/${util.generateRandomUUID()}.tmp`
  try {
    const encoded = new util.TextEncoder().encodeInto(JSON.stringify(doc))
    const bytes = new ArrayBuffer(encoded.byteLength)
    new Uint8Array(bytes).set(encoded)
    await writeNewFile(temp, bytes)
    await fs.rename(temp, `${dir}/manifest.json`)
  } catch (_e) {
    await removeTemp(temp)
    throw new Error('草稿保存失败，请检查存储空间')
  }
}

function sameContent(prev: Manifest, next: Manifest): boolean {
  if (prev.caption !== next.caption || prev.date !== next.date || prev.items.length !== next.items.length) {
    return false
  }
  for (let i = 0; i < prev.items.length; i++) {
    const left = prev.items[i]
    const right = next.items[i]
    if (left.isVideo !== right.isVideo || left.mimeType !== right.mimeType ||
      (left.contentDigest ? left.contentDigest !== right.contentDigest : left.name !== right.name)) {
      return false
    }
  }
  return true
}

function inputFor(dir: string, item: DraftItemJson): MediaFileInput {
  const file = new MediaFileInput()
  file.fileName = item.fileName || item.name
  file.mimeType = item.mimeType || (item.isVideo ? 'video/mp4' : 'image/jpeg')
  file.isVideo = !!item.isVideo
  file.cachePath = `${dir}/${item.name}`
  file.previewPath = item.previewName ? `${dir}/${item.previewName}` : file.cachePath
  file.draftId = item.draftId || item.name
  file.sourceUri = item.sourceUri || ''
  file.contentDigest = item.contentDigest || ''
  file.sizeBytes = item.sizeBytes || 0
  return file
}

/** 已提交文件只读。新增项使用独立文件名，失败时只需回滚新增文件。 */
async function stageItem(dir: string, source: MediaFileInput, previous: Manifest | null,
  created: string[]): Promise<DraftItemJson> {
  const size = await MediaFileAccess.size(source)
  const existing = previous?.items.find((item: DraftItemJson) => source.cachePath === `${dir}/${item.name}`)
  const name = existing ? existing.name : `${util.generateRandomUUID()}.${source.isVideo ? 'mp4' : 'jpg'}`
  const path = `${dir}/${name}`
  if (!existing) {
    created.push(path)
    await fs.copyFile(source.cachePath, path)
    if ((await fs.stat(path)).size !== size) {
      throw new Error('草稿文件复制不完整，请检查存储空间')
    }
  }
  const digest = source.contentDigest || await sha256File(path)
  let previewName = ''
  if (source.isVideo) {
    const preview = source.previewPath
    const hasPreview = preview.length > 0 && preview !== source.cachePath && await exists(preview) &&
      (await fs.stat(preview)).size > 0
    if (hasPreview && existing && preview === `${dir}/${existing.previewName}`) {
      previewName = existing.previewName
    } else if (hasPreview && existing && preview === `${path}.recovered.jpg`) {
      previewName = `${name}.recovered.jpg`
    } else {
      previewName = `${util.generateRandomUUID()}.cover.jpg`
      const dest = `${dir}/${previewName}`
      created.push(dest)
      if (hasPreview) {
        await fs.copyFile(preview, dest)
        if ((await fs.stat(dest)).size !== (await fs.stat(preview)).size) {
          throw new Error('视频封面复制不完整')
        }
      } else {
        await writeNewFile(dest, await VideoThumb.extract(path))
      }
    }
  }
  return {
    name: name, fileName: source.fileName, mimeType: source.mimeType, isVideo: source.isVideo,
    draftId: source.draftId || name, previewName: previewName, sourceUri: source.sourceUri,
    contentDigest: digest, sizeBytes: size,
  }
}

/** 已提交后再清理；中断留下的临时文件在下次保存时一并回收。 */
async function prune(dir: string, doc: Manifest): Promise<void> {
  try {
    const keep: string[] = ['manifest.json']
    for (const item of doc.items) {
      keep.push(item.name, item.previewName)
    }
    const names = await fs.listFile(dir)
    for (const name of names) {
      if (!keep.includes(name)) {
        await removeTemp(`${dir}/${name}`)
      }
    }
  } catch (_e) {
    // 新清单已生效，不能将清理失败作为保存失败返回。
  }
}

async function dropDirectory(dir: string): Promise<void> {
  if (!(await exists(dir))) {
    return
  }
  // 先整体移出可恢复命名空间，避免中断时读到半份草稿。
  const trash = `${dir}.discarded`
  if (await exists(trash)) {
    await fs.rmdir(trash)
  }
  await fs.rename(dir, trash)
  try { await fs.rmdir(trash) } catch (_e) {}
}

export class TimelineDraftStore {
  // 领用可能由 UIAbilityContext 发起，释放则可使用 ApplicationContext。
  // 保留实际目录，不能假设模块级与应用级 filesDir 必定相同。
  private static busy: Map<string, string> = new Map<string, string>()
  private static queue: Promise<void> = Promise.resolve()

  /** 目录交接、恢复、释放和保存共用一个串行边界，单次失败不阻塞后续重试。 */
  private static run<T>(action: () => Promise<T>): Promise<T> {
    const result = TimelineDraftStore.queue.then(action)
    TimelineDraftStore.queue = result.then(() => {}, () => {})
    return result
  }

  private static directory(context: common.UIAbilityContext, userId: string): string {
    return `${context.filesDir}/timeline-draft/${safeId(userId)}`
  }

  private static jobs(context: common.Context, userId: string): string {
    return `${context.filesDir}/timeline-upload/${safeId(userId)}`
  }

  static load(context: common.UIAbilityContext, userId: string): Promise<TimelineDraftSnapshot | null> {
    return TimelineDraftStore.run<TimelineDraftSnapshot | null>(async (): Promise<TimelineDraftSnapshot | null> => {
      const dir = TimelineDraftStore.directory(context, userId)
      await TimelineDraftStore.reclaimIdle(dir, TimelineDraftStore.jobs(context, userId), userId)
      const doc = await readManifest(dir)
      if (!doc) {
        return null
      }
      const snapshot = new TimelineDraftSnapshot()
      snapshot.caption = doc.caption
      snapshot.date = doc.date
      for (const item of doc.items) {
        const file = inputFor(dir, item)
        if (!(await exists(file.cachePath))) {
          throw new Error('草稿中的媒体已丢失，请重试或放弃草稿')
        }
        const size = (await fs.stat(file.cachePath)).size
        if (size <= 0 || (file.sizeBytes > 0 && size !== file.sizeBytes)) {
          throw new Error('草稿文件不完整，请重试或放弃草稿')
        }
        file.sizeBytes = size
        if (!file.contentDigest) {
          file.contentDigest = await sha256File(file.cachePath)
        }
        if (file.isVideo && (file.previewPath === file.cachePath || !(await exists(file.previewPath)) ||
          (await fs.stat(file.previewPath)).size === 0)) {
          const preview = `${file.cachePath}.recovered.jpg`
          try {
            if (!(await exists(preview)) || (await fs.stat(preview)).size <= 0) {
              await writeNewFile(preview, await VideoThumb.extract(file.cachePath))
            }
            file.previewPath = preview
          } catch (_e) {
            // 保留视频供用户删除或重试，提交前会再次生成并报告失败。
            file.previewPath = ''
          }
        }
        snapshot.files.push(file)
      }
      return snapshot
    })
  }

  static save(context: common.UIAbilityContext, userId: string, caption: string, date: string,
    files: MediaFileInput[]): Promise<MediaFileInput[]> {
    return TimelineDraftStore.run<MediaFileInput[]>(async (): Promise<MediaFileInput[]> => {
      const dir = TimelineDraftStore.directory(context, userId)
      const doc: Manifest = { caption: caption.trim(), date: date, items: [] }
      if (!doc.caption && !files.length) {
        await dropDirectory(dir)
        return []
      }
      if (files.length > 20) {
        throw new Error('最多选择 20 项')
      }
      await ensureDirectory(dir)
      const previous = await readManifest(dir)
      const created: string[] = []
      try {
        for (const source of files) {
          doc.items.push(await stageItem(dir, source, previous, created))
        }
        if (previous && previous.requestId && sameContent(previous, doc)) {
          doc.requestId = previous.requestId
        }
        await commitManifest(dir, doc)
      } catch (e) {
        for (const path of created) {
          await removeTemp(path)
        }
        throw new Error(e instanceof Error && /[\u4e00-\u9fff]/.test(e.message) ?
          e.message : '草稿保存失败，请检查存储空间后重试')
      }
      await prune(dir, doc)
      for (const source of files) {
        await MediaFileAccess.removePicked(source)
      }
      return doc.items.map((item: DraftItemJson) => inputFor(dir, item))
    })
  }

  static adopt(context: common.UIAbilityContext, userId: string, jobId: string,
    files: MediaFileInput[]): Promise<string> {
    return TimelineDraftStore.run<string>(async (): Promise<string> => {
      const src = TimelineDraftStore.directory(context, userId)
      const doc = await readManifest(src)
      if (!jobId.trim() || !doc || !files.length || doc.items.length !== files.length) {
        throw new Error('草稿未保存，请重试')
      }
      for (let i = 0; i < files.length; i++) {
        const item = doc.items[i]
        if (files[i].cachePath !== `${src}/${item.name}` || files[i].contentDigest !== item.contentDigest ||
          await MediaFileAccess.size(files[i]) !== item.sizeBytes) {
          throw new Error('草稿已变化，请重新保存')
        }
      }
      const root = TimelineDraftStore.jobs(context, userId)
      const dest = `${root}/${safeId(jobId)}`
      await ensureDirectory(root)
      if (await exists(dest)) {
        throw new Error('上传任务已存在，请重试')
      }
      const requestId = doc.requestId?.trim() || jobId
      if (doc.requestId !== requestId) {
        doc.requestId = requestId
        await commitManifest(src, doc)
      }
      try {
        await fs.rename(src, dest)
      } catch (_e) {
        throw new Error('无法创建上传任务，草稿已保留，请重试')
      }
      TimelineDraftStore.busy.set(`${safeId(userId)}/${safeId(jobId)}`, dest)
      for (let i = 0; i < files.length; i++) {
        const item = doc.items[i]
        files[i].cachePath = `${dest}/${item.name}`
        files[i].previewPath = item.previewName ? `${dest}/${item.previewName}` : files[i].cachePath
      }
      return requestId
    })
  }

  static markIdle(_context: common.Context, userId: string, jobId: string): void {
    TimelineDraftStore.busy.delete(`${safeId(userId)}/${safeId(jobId)}`)
  }

  static release(context: common.Context, userId: string, jobId: string): Promise<void> {
    return TimelineDraftStore.run<void>(async (): Promise<void> => {
      const key = `${safeId(userId)}/${safeId(jobId)}`
      const dir = TimelineDraftStore.busy.get(key) ?? `${TimelineDraftStore.jobs(context, userId)}/${safeId(jobId)}`
      await dropDirectory(dir)
      TimelineDraftStore.busy.delete(key)
    })
  }

  private static async reclaimIdle(draft: string, root: string, userId: string): Promise<void> {
    if (await exists(`${draft}/manifest.json`) || !(await exists(root))) {
      return
    }
    let newest = ''
    let newestTime = -1
    for (const name of await fs.listFile(root)) {
      const dir = `${root}/${name}`
      if (name.endsWith('.discarded')) {
        try { await fs.rmdir(dir) } catch (_e) {}
        continue
      }
      if (safeId(name) !== name || TimelineDraftStore.busy.has(`${safeId(userId)}/${name}`) ||
        !(await exists(`${dir}/manifest.json`))) {
        continue
      }
      const time = (await fs.stat(dir)).mtime
      if (time > newestTime) {
        newestTime = time
        newest = name
      }
    }
    if (!newest) {
      return
    }
    const job = `${root}/${newest}`
    const doc = await readManifest(job)
    if (doc && !doc.requestId) {
      doc.requestId = newest
      await commitManifest(job, doc)
    }
    await ensureDirectory(draft.substring(0, draft.lastIndexOf('/')))
    await dropDirectory(draft)
    await fs.rename(job, draft)
  }

  static discard(context: common.UIAbilityContext, userId: string): Promise<void> {
    return TimelineDraftStore.run<void>(() => dropDirectory(TimelineDraftStore.directory(context, userId)))
  }

  static problem(file: MediaFileInput): string | null {
    return mediaSizeProblem(file.sizeBytes || file.data.byteLength, file.isVideo)
  }
}
