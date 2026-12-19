import { fileIo as fs } from '@kit.CoreFileKit'
import type { BusinessError } from '@kit.BasicServicesKit'
import { MediaFileInput } from '../model/Models'
import { VideoThumb } from './VideoThumb'

const IMAGE_MAX = 30 * 1024 * 1024
const VIDEO_MAX = 200 * 1024 * 1024

/** 部分系统对不存在的父目录直接抛 ENOENT；权限、磁盘等错误不能当成文件不存在。 */
export async function exists(path: string): Promise<boolean> {
  try {
    return await fs.access(path)
  } catch (e) {
    if ((e as BusinessError).code === 13900002) {
      return false
    }
    throw new Error('无法访问媒体目录，请检查存储空间')
  }
}

export async function ensureDirectory(dir: string): Promise<void> {
  if (await exists(dir)) {
    return
  }
  try {
    await fs.mkdir(dir, true)
  } catch (_e) {
    if (!(await exists(dir))) {
      throw new Error('无法创建媒体目录，请检查存储空间')
    }
  }
}

export async function removeTemp(path: string): Promise<void> {
  try {
    await fs.unlink(path)
  } catch (_e) {
    // 临时副本可能已被系统清理，不覆盖原操作结果。
  }
}

/** 仅写新文件；短写或关闭失败不留下看似可用的半个文件。 */
export async function writeNewFile(path: string, bytes: ArrayBuffer): Promise<void> {
  const out = await fs.open(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC)
  try {
    try {
      if (bytes.byteLength === 0 || await fs.write(out.fd, bytes) !== bytes.byteLength) {
        throw new Error('文件写入不完整')
      }
      await fs.fsync(out.fd)
    } finally {
      await fs.close(out)
    }
  } catch (_e) {
    await removeTemp(path)
    throw new Error('无法保存文件，请检查存储空间')
  }
}

export function mediaSizeProblem(size: number, isVideo: boolean): string | null {
  if (size <= 0) {
    return '媒体文件为空，请重新选择'
  }
  if (size > (isVideo ? VIDEO_MAX : IMAGE_MAX)) {
    return isVideo ? '视频不能超过 200 MB' : '图片不能超过 30 MB'
  }
  return null
}

export class MediaFileAccess {
  static async size(file: MediaFileInput): Promise<number> {
    let size = 0
    if (file.cachePath.length > 0) {
      try {
        const stat = await fs.stat(file.cachePath)
        if (!stat.isFile() || (file.sizeBytes > 0 && file.sizeBytes !== stat.size)) {
          throw new Error('媒体文件已变化')
        }
        size = stat.size
      } catch (_e) {
        throw new Error('媒体文件已丢失或损坏，请重新选择')
      }
    } else {
      size = file.data.byteLength
    }
    const problem = mediaSizeProblem(size, file.isVideo)
    if (problem !== null) {
      throw new Error(problem)
    }
    return size
  }

  /** 兼容头像、空间封面等单张小图；视频主体不得切回整文件读取。 */
  static async bytes(file: MediaFileInput): Promise<ArrayBuffer> {
    if (file.isVideo) {
      throw new Error('请使用视频文件路径上传')
    }
    if (file.data.byteLength > 0) {
      return file.data
    }
    return MediaFileAccess.readImage(file.cachePath, IMAGE_MAX)
  }

  private static async readImage(path: string, max: number): Promise<ArrayBuffer> {
    try {
      const src = await fs.open(path, fs.OpenMode.READ_ONLY)
      try {
        const size = (await fs.stat(src.fd)).size
        if (size <= 0 || size > max) {
          throw new Error('图片大小异常')
        }
        const data = new ArrayBuffer(size)
        let offset = await fs.read(src.fd, data)
        while (offset < size) {
          const part = new ArrayBuffer(Math.min(256 * 1024, size - offset))
          const read = await fs.read(src.fd, part)
          if (read <= 0) {
            throw new Error('图片不完整')
          }
          new Uint8Array(data, offset, read).set(new Uint8Array(part, 0, read))
          offset += read
        }
        return data
      } finally {
        await fs.close(src)
      }
    } catch (_e) {
      throw new Error('图片读取失败，请重新选择')
    }
  }

  static async ensureCover(file: MediaFileInput): Promise<void> {
    if (!file.isVideo) {
      return
    }
    if (!file.thumbData || !file.thumbData.byteLength) {
      if (file.previewPath.length > 0 && file.previewPath !== file.cachePath) {
        try {
          const bytes = await MediaFileAccess.readImage(file.previewPath, 4 * 1024 * 1024)
          const jpeg = new Uint8Array(bytes)
          if (jpeg[0] === 0xff && jpeg[1] === 0xd8 && jpeg[jpeg.length - 2] === 0xff && jpeg[jpeg.length - 1] === 0xd9) {
            file.thumbData = bytes
          }
        } catch (_e) {
          // 旧草稿无封面或预览被系统清理，重新取帧。
        }
      }
      if (!file.thumbData || !file.thumbData.byteLength) {
        file.thumbData = await VideoThumb.extract(file.cachePath)
      }
    }
    if (!file.thumbFileName) {
      file.thumbFileName = `${file.fileName.replace(/\.[^.]+$/, '') || 'video'}-thumbnail.jpg`
    }
  }

  /** 只回收选择器私有缓存，不触碰相册、持久草稿或正在上传的目录。 */
  static async removePicked(file: MediaFileInput): Promise<void> {
    const paths = [file.cachePath, file.previewPath]
    for (let i = 0; i < paths.length; i++) {
      if (/\/cache\/picked_media\/[\w.\-]+$/.test(paths[i]) && paths.indexOf(paths[i]) === i) {
        await removeTemp(paths[i])
      }
    }
  }
}
