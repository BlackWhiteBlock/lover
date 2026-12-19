package com.lover.app.core.media

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Looper
import android.util.LruCache
import android.util.Size
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.PlayCircle
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import com.lover.app.core.design.Peach
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

private val knownMediaTypes = LruCache<Uri, Boolean>(128)

/** 工作线程读取真实 MIME；旧的同步 UI 调用只用缓存或 URI 提示，不阻塞主线程。 */
fun isLocalVideoUri(context: Context, uri: Uri): Boolean {
    if (Looper.myLooper() == Looper.getMainLooper()) {
        knownMediaTypes.get(uri)?.let { return it }
    } else {
        val mime = mediaResult { context.contentResolver.getType(uri) }.getOrNull()
        if (mime != null && (mime.startsWith("video/", true) || mime.startsWith("image/", true))) {
            return mime.startsWith("video/", true).also { knownMediaTypes.put(uri, it) }
        }
    }
    val name = uri.lastPathSegment?.lowercase().orEmpty()
    if (name.startsWith("video:") || uri.path?.contains("/video/media/", ignoreCase = true) == true) return true
    return listOf(".mp4", ".mov", ".m4v", ".mkv", ".3gp", ".webm", ".avi").any { name.endsWith(it) }
}

/** null 表示尚在解析，避免把只有数字 ID 的视频先交给图片解码器。 */
@Composable
fun rememberLocalVideoUri(context: Context, uri: Uri): Boolean? = key(uri) {
    val isVideo by produceState<Boolean?>(initialValue = null, context, uri) {
        value = withContext(Dispatchers.IO) { isLocalVideoUri(context, uri) }
    }
    isVideo
}

/** 本地视频封面：优先系统缩略图，失败再抽帧。 */
suspend fun loadLocalVideoThumbnail(context: Context, uri: Uri, maxSize: Int = 512): Bitmap? =
    withContext(videoFrameDispatcher) {
        val limit = maxSize.coerceIn(1, 512)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            mediaResult {
                context.contentResolver.loadThumbnail(uri, Size(limit, limit), null).fitThumbnail(limit)
            }.getOrNull()?.let { return@withContext it }
        }
        ensureActive()
        mediaResult { decodeVideoFrame(context, uri, limit) }.getOrNull()
    }

@Composable
fun LocalMediaThumb(
    uri: Uri,
    modifier: Modifier = Modifier,
    contentDescription: String? = null,
    showVideoBadge: Boolean = true,
) {
    val context = LocalContext.current
    // 换 URI 时连同旧图和类型一起丢弃，避免拖动排序或换图时短暂显示上一张。
    val isVideo = rememberLocalVideoUri(context, uri)
    if (isVideo == null) {
        Box(modifier = modifier.background(Peach.copy(alpha = 0.45f)))
        return
    }
    if (isVideo == false) {
        AsyncImage(
            model = uri,
            contentDescription = contentDescription,
            modifier = modifier,
            contentScale = ContentScale.Crop,
        )
        return
    }

    key(uri) {
        VideoThumb(uri, modifier, contentDescription, showVideoBadge)
    }
}

@Composable
private fun VideoThumb(
    uri: Uri,
    modifier: Modifier,
    contentDescription: String?,
    showVideoBadge: Boolean,
) {
    val context = LocalContext.current
    val thumb by produceState<Bitmap?>(initialValue = null, context, uri) {
        value = loadLocalVideoThumbnail(context, uri)
    }

    Box(modifier = modifier, contentAlignment = Alignment.Center) {
        if (thumb != null) {
            AsyncImage(
                model = thumb,
                contentDescription = contentDescription,
                modifier = Modifier.fillMaxSize(),
                contentScale = ContentScale.Crop,
            )
        } else {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Peach.copy(alpha = 0.45f)),
            )
        }
        if (showVideoBadge) {
            Icon(
                Icons.Rounded.PlayCircle,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(28.dp),
            )
        }
    }
}
