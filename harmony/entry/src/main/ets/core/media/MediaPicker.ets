/**
 * MediaPicker — PhotoViewPicker + sandbox copy. Batch results are path-based.
 *
 * PhotoViewPicker returns temporary read-only URIs (安全访问图库).
 * They are NOT filesystem paths — must open with READ_ONLY then copy by FD.
 */
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import type { common } from '@kit.AbilityKit'
import { MediaFileInput } from '../model/Models'
import { VideoThumb } from './VideoThumb'
import { ImageNormalizer } from './ImageNormalizer'
import { sha256File } from './MediaDigest'
import { ensureDirectory, mediaSizeProblem, removeTemp, writeNewFile } from './MediaFileAccess'

export interface PickedMediaFile {
  data: ArrayBuffer
  sizeBytes: number
  fileName: string
  mimeType: string
  isVideo: boolean
  /** Local sandbox path after copy (original media). */
  cachePath: string
  /** Image-component path (video → JPEG cover). */
  previewPath: string
  thumbData: ArrayBuffer | null
  thumbFileName: string
  sourceUri: string
  contentDigest: string
}

const VIDEO_MIME_PREFIX = 'video/'

function mimeFromExtension(ext: string): string {
  switch (ext.toLowerCase()) {
    case 'jpg': return 'image/jpeg'
    case 'jpeg': return 'image/jpeg'
    case 'png': return 'image/png'
    case 'gif': return 'image/gif'
    case 'webp': return 'image/webp'
    case 'heic': return 'image/heic'
    case 'heif': return 'image/heif'
    case 'bmp': return 'image/bmp'
    case 'mp4': return 'video/mp4'
    case 'mov': return 'video/quicktime'
    case 'avi': return 'video/x-msvideo'
    case 'mkv': return 'video/x-matroska'
    case '3gp': return 'video/3gpp'
    default: return 'application/octet-stream'
  }
}

function extractFileName(uri: string): string {
  const lastSlash = uri.lastIndexOf('/')
  if (lastSlash >= 0 && lastSlash < uri.length - 1) {
    const raw = uri.substring(lastSlash + 1)
    const q = raw.indexOf('?')
    const name = q >= 0 ? raw.substring(0, q) : raw
    // Picker URIs often end with opaque ids without extension — keep as hint only
    if (name.length > 0 && name.length < 120) {
      return decodeURIComponent(name)
    }
  }
  return `media_${Date.now()}`
}

function detectMimeType(uri: string, fileName: string): string {
  const fromName = fileName.split('.').pop() ?? ''
  if (fromName && fromName.length <= 5 && fromName.indexOf('/') < 0) {
    const mime = mimeFromExtension(fromName)
    if (mime !== 'application/octet-stream') {
      return mime
    }
  }
  const lower = uri.toLowerCase()
  if (lower.includes('video') || lower.includes('/vid')) {
    return 'video/mp4'
  }
  if (lower.includes('image') || lower.includes('/img') || lower.includes('photo')) {
    return 'image/jpeg'
  }
  const ext = uri.split('.').pop() ?? ''
  const cleanExt = ext.includes('?') ? ext.split('?')[0] : ext
  if (cleanExt && cleanExt.length <= 5) {
    return mimeFromExtension(cleanExt)
  }
  return 'image/jpeg'
}

function ensureExtension(fileName: string, mimeType: string, isVideo: boolean): string {
  if (fileName.includes('.') && fileName.lastIndexOf('.') > 0) {
    const ext = fileName.substring(fileName.lastIndexOf('.') + 1)
    if (ext.length > 0 && ext.length <= 5 && /^[a-zA-Z0-9]+$/.test(ext)) {
      return fileName
    }
  }
  if (isVideo || mimeType.startsWith(VIDEO_MIME_PREFIX)) {
    return `${fileName}.mp4`
  }
  if (mimeType === 'image/png') {
    return `${fileName}.png`
  }
  if (mimeType === 'image/webp') {
    return `${fileName}.webp`
  }
  if (mimeType === 'image/heic' || mimeType === 'image/heif') {
    return `${fileName}.heic`
  }
  return `${fileName}.jpg`
}

async function importMedia(dir: string, uri: string): Promise<PickedMediaFile> {
  let fileName = extractFileName(uri)
  let mimeType = detectMimeType(uri, fileName)
  const isVideo = mimeType.startsWith(VIDEO_MIME_PREFIX)
  fileName = ensureExtension(fileName, mimeType, isVideo)
  const copied = `${dir}/${util.generateRandomUUID()}_${fileName.replace(/[^\w.\-]/g, '_')}`
  const preview = `${copied}.cover.jpg`
  try {
    const src = await fs.open(uri, fs.OpenMode.READ_ONLY)
    try {
      const size = (await fs.stat(src.fd)).size
      const problem = mediaSizeProblem(size, isVideo)
      if (problem !== null) {
        throw new Error(problem)
      }
      await fs.copyFile(src.fd, copied)
      if ((await fs.stat(copied)).size !== size) {
        throw new Error('媒体复制不完整，请重新选择')
      }
    } finally {
      await fs.close(src)
    }
    const path = isVideo ? copied : await ImageNormalizer.fit(copied)
    if (path !== copied) {
      mimeType = 'image/jpeg'
      fileName = `${fileName.replace(/\.[^.]+$/, '')}.jpg`
      await removeTemp(copied)
    }
    const sizeBytes = (await fs.stat(path)).size
    const problem = mediaSizeProblem(sizeBytes, isVideo)
    if (problem !== null) {
      throw new Error(problem)
    }
    if (isVideo) {
      await writeNewFile(preview, await VideoThumb.extract(path))
    }
    return {
      fileName: fileName, mimeType: mimeType, isVideo: isVideo, cachePath: path,
      previewPath: isVideo ? preview : path, sourceUri: uri, sizeBytes: sizeBytes,
      data: new ArrayBuffer(0), thumbData: null, thumbFileName: '',
      contentDigest: await sha256File(path),
    }
  } catch (e) {
    await removeTemp(copied)
    await removeTemp(`${copied}.fitted.jpg`)
    await removeTemp(preview)
    throw new Error(e instanceof Error && /[\u4e00-\u9fff]/.test(e.message) ?
      e.message : '无法读取媒体，请检查存储空间后重新选择')
  }
}

/** Yield so we are outside PhotoViewPicker's immediate return stack (system requirement). */
function deferAfterPicker(): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(() => {
      resolve()
    }, 0)
  })
}

export class MediaPicker {
  private context: common.UIAbilityContext
  warning: string = ''

  constructor(context: common.UIAbilityContext) {
    this.context = context
  }

  async pickMedia(maxItems: number = 20, allowVideo: boolean = true): Promise<PickedMediaFile[]> {
    this.warning = ''
    if (maxItems <= 0) {
      return []
    }
    const picker = new photoAccessHelper.PhotoViewPicker()
    const selectOptions: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions()
    selectOptions.MIMEType = allowVideo
      ? photoAccessHelper.PhotoViewMIMETypes.IMAGE_VIDEO_TYPE
      : photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE
    selectOptions.maxSelectNumber = maxItems

    const photoSelectResult = await picker.select(selectOptions)
    if (!photoSelectResult || photoSelectResult.photoUris.length === 0) {
      return []
    }

    // Persist URI list, then open AFTER picker UI has fully returned.
    const uris: string[] = photoSelectResult.photoUris.slice()
    await deferAfterPicker()

    const files: PickedMediaFile[] = []
    const errors: string[] = []

    const dir = `${this.context.cacheDir}/picked_media`
    await ensureDirectory(dir)
    for (let i = 0; i < Math.min(maxItems, uris.length); i++) {
      try {
        files.push(await importMedia(dir, uris[i]))
      } catch (readErr) {
        const msg = readErr instanceof Error ? readErr.message : String(readErr)
        errors.push(msg)
      }
    }

    if (files.length === 0 && errors.length > 0) {
      throw new Error(errors[0])
    }
    if (errors.length > 0 && files.length > 0) {
      this.warning = `有 ${errors.length} 项未能添加：${errors[0]}`
    }
    return files
  }

  async pickImages(maxItems: number = 20): Promise<PickedMediaFile[]> {
    return this.pickMedia(maxItems, false)
  }

  static toMediaInputs(picked: PickedMediaFile[]): MediaFileInput[] {
    const result: MediaFileInput[] = []
    for (let index = 0; index < picked.length; index++) {
      const p = picked[index]
      const input = new MediaFileInput()
      input.data = p.data
      input.sizeBytes = p.sizeBytes
      input.fileName = p.fileName
      input.mimeType = p.mimeType
      input.isVideo = p.isVideo
      input.cachePath = p.cachePath
      input.previewPath = p.previewPath.length > 0 ? p.previewPath : p.cachePath
      input.thumbData = p.thumbData
      input.thumbFileName = p.thumbFileName
      input.sourceUri = p.sourceUri
      input.contentDigest = p.contentDigest
      input.draftId = util.generateRandomUUID()
      result.push(input)
    }
    return result
  }
}
