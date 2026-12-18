package com.lover.app.core.media

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import androidx.annotation.RequiresApi
import androidx.exifinterface.media.ExifInterface
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * 只处理七牛同步缩略图吃不下的照片：超过 20MB，或宽高超过 3 万、总像素超过 1.5 亿。
 * 规格内的原图原样上传。压完的 JPEG 控制在 20MB 以内、长边不超过 4096，方便列表出图。
 */
object ImageUploadNormalizer {
    private const val QINIU_SYNC_BYTES = 20L * 1024 * 1024
    private const val PIXEL_MAX = 150_000_000L
    private const val SIDE_MAX = 30_000

    sealed class Result {
        data object Keep : Result()
        data class Replaced(val file: File) : Result()
    }

    fun normalize(context: Context, uri: Uri, sizeBytes: Long): Result {
        val bounds = readBounds(context, uri)
        if (!overSpec(sizeBytes, bounds)) return Result.Keep
        val file = runCatching { shrink(context, uri) }.getOrNull()
        if (file != null && file.length() in 1..QINIU_SYNC_BYTES) {
            return Result.Replaced(file)
        }
        file?.delete()
        if (sizeBytes > MediaUploadPolicy.IMAGE_MAX_BYTES) {
            throw IllegalArgumentException("图片不能超过 30 MB")
        }
        return Result.Keep
    }

    private fun overSpec(sizeBytes: Long, bounds: Pair<Int, Int>?): Boolean {
        if (sizeBytes > QINIU_SYNC_BYTES) return true
        val width = bounds?.first ?: return false
        val height = bounds.second
        if (width <= 0 || height <= 0) return false
        if (width > SIDE_MAX || height > SIDE_MAX) return true
        return width.toLong() * height.toLong() > PIXEL_MAX
    }

    private fun shrink(context: Context, uri: Uri): File? {
        val edges = intArrayOf(4096, 3072, 2048)
        val qualities = intArrayOf(85, 75, 60)
        for (edge in edges) {
            val bitmap = decode(context, uri, edge) ?: return null
            try {
                for (quality in qualities) {
                    val file = writeJpeg(context, bitmap, quality)
                    if (file.length() in 1..QINIU_SYNC_BYTES) return file
                    file.delete()
                }
            } finally {
                if (!bitmap.isRecycled) bitmap.recycle()
            }
        }
        return null
    }

    private fun decode(context: Context, uri: Uri, longEdge: Int): Bitmap? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            decodeWithImageDecoder(context, uri, longEdge)?.let { return it }
        }
        return decodeWithBitmapFactory(context, uri, longEdge)
    }

    @RequiresApi(Build.VERSION_CODES.P)
    private fun decodeWithImageDecoder(context: Context, uri: Uri, longEdge: Int): Bitmap? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return null
        return runCatching {
            val source = ImageDecoder.createSource(context.contentResolver, uri)
            ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val width = info.size.width
                val height = info.size.height
                val maxSide = max(width, height)
                if (maxSide > longEdge && maxSide > 0) {
                    val scale = longEdge.toFloat() / maxSide
                    decoder.setTargetSize(
                        (width * scale).roundToInt().coerceAtLeast(1),
                        (height * scale).roundToInt().coerceAtLeast(1),
                    )
                }
            }
        }.getOrNull()
    }

    private fun decodeWithBitmapFactory(context: Context, uri: Uri, longEdge: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { input ->
            BitmapFactory.decodeStream(input, null, bounds)
        }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (max(bounds.outWidth, bounds.outHeight) / sample > longEdge) sample *= 2
        val options = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val decoded = context.contentResolver.openInputStream(uri)?.use { input ->
            BitmapFactory.decodeStream(input, null, options)
        } ?: return null
        val oriented = applyExif(context, uri, decoded)
        val maxSide = max(oriented.width, oriented.height)
        if (maxSide <= longEdge) return oriented
        val scale = longEdge.toFloat() / maxSide
        val scaled = Bitmap.createScaledBitmap(
            oriented,
            (oriented.width * scale).roundToInt().coerceAtLeast(1),
            (oriented.height * scale).roundToInt().coerceAtLeast(1),
            true,
        )
        if (scaled !== oriented && !oriented.isRecycled) oriented.recycle()
        return scaled
    }

    private fun applyExif(context: Context, uri: Uri, bitmap: Bitmap): Bitmap {
        val orientation = runCatching {
            context.contentResolver.openInputStream(uri)?.use { input ->
                ExifInterface(input).getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL,
                )
            }
        }.getOrNull() ?: return bitmap
        val degrees = when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> return bitmap
        }
        val matrix = Matrix().apply { postRotate(degrees) }
        val rotated = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        if (rotated !== bitmap && !bitmap.isRecycled) bitmap.recycle()
        return rotated
    }

    private fun readBounds(context: Context, uri: Uri): Pair<Int, Int>? {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)?.use { input ->
            BitmapFactory.decodeStream(input, null, options)
        }
        if (options.outWidth <= 0 || options.outHeight <= 0) return null
        return options.outWidth to options.outHeight
    }

    private fun writeJpeg(context: Context, bitmap: Bitmap, quality: Int): File {
        val dir = File(context.cacheDir, "upload-images").apply { mkdirs() }
        val cutoff = System.currentTimeMillis() - 24L * 60L * 60L * 1000L
        dir.listFiles()?.forEach { file ->
            if (file.lastModified() < cutoff) file.delete()
        }
        val dest = File(dir, "${UUID.randomUUID()}.jpg")
        FileOutputStream(dest).use { output ->
            if (!bitmap.compress(Bitmap.CompressFormat.JPEG, quality, output)) {
                error("无法压缩照片")
            }
        }
        return dest
    }
}
