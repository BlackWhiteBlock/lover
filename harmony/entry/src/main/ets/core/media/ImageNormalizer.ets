/**
 * 只压七牛同步缩略图吃不下的照片。规格内的文件原样返回。
 */
import { image } from '@kit.ImageKit'
import { fileIo as fs } from '@kit.CoreFileKit'

export class ImageNormalizer {
  private static readonly QINIU_SYNC: number = 20 * 1024 * 1024
  private static readonly PIXEL_MAX: number = 150000000
  private static readonly SIDE_MAX: number = 30_000

  static async fit(path: string): Promise<string> {
    if (path.length === 0 || !fs.accessSync(path)) {
      return path
    }
    const size = fs.statSync(path).size
    let file: fs.File | null = null
    let source: image.ImageSource | null = null
    try {
      file = fs.openSync(path, fs.OpenMode.READ_ONLY)
      source = image.createImageSource(file.fd)
      const info = await source.getImageInfo()
      const width = info.size.width
      const height = info.size.height
      if (!ImageNormalizer.overSpec(size, width, height)) {
        return path
      }
      const jpeg = await ImageNormalizer.shrink(source, width, height)
      if (jpeg.byteLength <= 0 || jpeg.byteLength > ImageNormalizer.QINIU_SYNC) {
        return path
      }
      const dest = `${path}.fitted.jpg`
      ImageNormalizer.write(dest, jpeg)
      return dest
    } catch (_e) {
      return path
    } finally {
      if (source !== null) {
        try {
          source.release()
        } catch (_e) {
          // ignore
        }
      }
      if (file !== null) {
        try {
          fs.closeSync(file)
        } catch (_e) {
          // ignore
        }
      }
    }
  }

  private static overSpec(size: number, width: number, height: number): boolean {
    if (size > ImageNormalizer.QINIU_SYNC) {
      return true
    }
    if (width <= 0 || height <= 0) {
      return false
    }
    if (width > ImageNormalizer.SIDE_MAX || height > ImageNormalizer.SIDE_MAX) {
      return true
    }
    return width * height > ImageNormalizer.PIXEL_MAX
  }

  private static async shrink(source: image.ImageSource, width: number, height: number): Promise<ArrayBuffer> {
    const edges: number[] = [4096, 3072, 2048]
    const qualities: number[] = [85, 75, 60]
    for (let edgeIndex = 0; edgeIndex < edges.length; edgeIndex++) {
      const pixel = await ImageNormalizer.decode(source, width, height, edges[edgeIndex])
      if (pixel === null) {
        return new ArrayBuffer(0)
      }
      const packer = image.createImagePacker()
      try {
        for (let qualityIndex = 0; qualityIndex < qualities.length; qualityIndex++) {
          const opts: image.PackingOption = { format: 'image/jpeg', quality: qualities[qualityIndex] }
          const bytes = await packer.packing(pixel, opts)
          if (bytes.byteLength > 0 && bytes.byteLength <= ImageNormalizer.QINIU_SYNC) {
            return bytes
          }
        }
      } catch (_e) {
        return new ArrayBuffer(0)
      } finally {
        packer.release()
        try {
          await pixel.release()
        } catch (_e) {
          // ignore
        }
      }
    }
    return new ArrayBuffer(0)
  }

  private static async decode(
    source: image.ImageSource,
    width: number,
    height: number,
    longEdge: number,
  ): Promise<image.PixelMap | null> {
    const maxSide = Math.max(width, height)
    let targetW = width
    let targetH = height
    if (maxSide > longEdge && maxSide > 0) {
      const scale = longEdge / maxSide
      targetW = Math.max(1, Math.round(width * scale))
      targetH = Math.max(1, Math.round(height * scale))
    }
    let sample = 1
    while (sample < 32 && Math.floor(maxSide / (sample * 2)) >= longEdge) {
      sample *= 2
    }
    const opts: image.DecodingOptions = {
      sampleSize: sample,
      desiredSize: { width: targetW, height: targetH },
    }
    try {
      return await source.createPixelMap(opts)
    } catch (_e) {
      return null
    }
  }

  private static write(path: string, bytes: ArrayBuffer): void {
    let out: fs.File | null = null
    try {
      out = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC)
      fs.writeSync(out.fd, bytes)
    } finally {
      if (out !== null) {
        fs.closeSync(out)
      }
    }
  }
}
