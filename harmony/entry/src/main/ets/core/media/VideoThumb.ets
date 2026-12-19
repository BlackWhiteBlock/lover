import { media } from '@kit.MediaKit'
import { image } from '@kit.ImageKit'
import { fileIo as fs } from '@kit.CoreFileKit'

/** 取帧与保存分开，恢复草稿或上传重试时无需依赖页面 context。 */
export class VideoThumb {
  static async extract(videoPath: string): Promise<ArrayBuffer> {
    let src: fs.File | null = null
    let generator: media.AVImageGenerator | null = null
    let pixel: image.PixelMap | null = null
    let packer: image.ImagePacker | null = null
    try {
      src = await fs.open(videoPath, fs.OpenMode.READ_ONLY)
      generator = await media.createAVImageGenerator()
      generator.fdSrc = { fd: src.fd }
      pixel = await generator.fetchFrameByTime(0, media.AVImageQueryOptions.AV_IMAGE_QUERY_NEXT_SYNC,
        { width: 720, height: 720 })
      packer = image.createImagePacker()
      const jpeg = await packer.packing(pixel, { format: 'image/jpeg', quality: 82 })
      if (jpeg.byteLength === 0) {
        throw new Error('封面为空')
      }
      return jpeg
    } catch (_e) {
      throw new Error('无法生成视频封面，请重试或更换视频')
    } finally {
      if (packer !== null) {
        try { await packer.release() } catch (_e) {}
      }
      if (pixel !== null) {
        try { await pixel.release() } catch (_e) {}
      }
      if (generator !== null) {
        try { await generator.release() } catch (_e) {}
      }
      if (src !== null) {
        try { await fs.close(src) } catch (_e) {}
      }
    }
  }
}
