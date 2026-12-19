package com.lover.app.core.media

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import androidx.core.graphics.scale
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.ByteArrayOutputStream
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

data class VideoThumbnail(val bytes: ByteArray, val fileName: String)

// 预览和上传共享解码预算；Android 8.0 只能先解整帧，必须串行处理。
internal val videoFrameDispatcher = Dispatchers.IO.limitedParallelism(
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) 2 else 1,
)

internal suspend fun decodeVideoFrame(context: Context, uri: Uri, maxSize: Int): Bitmap? {
    val retriever = MediaMetadataRetriever()
    try {
        retriever.setDataSource(context, uri)
        val scaled = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1
        if (!scaled) {
            val width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull()
            val height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull()
            if (width == null || height == null || width <= 0 || height <= 0 ||
                width.toLong() * height > 4096L * 2160
            ) return null
        }
        val duration = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
            ?.toLongOrNull() ?: 0L
        val candidates = if (duration > 0) {
            listOf(duration.coerceAtMost(1_000L) * 1_000L, duration / 2 * 1_000L, 0L, -1L)
        } else {
            listOf(0L, 1_000_000L, -1L)
        }
        for (time in candidates.distinct()) {
            currentCoroutineContext().ensureActive()
            val frame = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                retriever.getScaledFrameAtTime(time, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, maxSize, maxSize)
            } else {
                retriever.getFrameAtTime(time, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            }
            if (frame != null) return frame.fitThumbnail(maxSize)
        }
        return null
    } finally {
        try {
            retriever.release()
        } catch (_: java.io.IOException) {
            // MediaMetadataRetriever.release 在新版系统上可能报告关闭失败。
        }
    }
}

internal fun Bitmap.fitThumbnail(maxSize: Int): Bitmap {
    val largest = maxOf(width, height)
    if (largest <= maxSize) return this
    val ratio = maxSize.toFloat() / largest
    return try {
        scale((width * ratio).toInt().coerceAtLeast(1), (height * ratio).toInt().coerceAtLeast(1))
    } finally {
        recycle()
    }
}

@Singleton
class VideoThumbnailExtractor @Inject constructor(
    @ApplicationContext private val context: Context,
) {
    suspend fun extract(uri: Uri, sourceName: String): VideoThumbnail =
        withContext(videoFrameDispatcher) {
            val frame = try {
                decodeVideoFrame(context, uri, 1280)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                throw IllegalArgumentException("无法从视频提取封面，请选择其他视频", error)
            } ?: throw IllegalArgumentException("无法从视频提取封面，请选择其他视频")

            val output = ByteArrayOutputStream()
            try {
                ensureActive()
                check(frame.compress(Bitmap.CompressFormat.JPEG, 82, output)) { "视频封面压缩失败" }
            } finally {
                frame.recycle()
            }
            val baseName = sourceName.substringBeforeLast('.', sourceName)
            VideoThumbnail(output.toByteArray(), "$baseName-thumbnail.jpg")
        }
}
