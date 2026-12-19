package com.lover.app.core.media

import android.content.Context
import android.net.Uri
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.security.MessageDigest
import kotlinx.coroutines.CancellationException

/** 可恢复的媒体读取错误交给调用者处理，协程取消必须继续向上传递。 */
internal inline fun <T> mediaResult(block: () -> T): Result<T> = try {
    Result.success(block())
} catch (cancelled: CancellationException) {
    throw cancelled
} catch (error: Exception) {
    Result.failure(error)
}

/** 一张本地照片或视频的判重身份。相册地址和内容摘要任一相同，就算同一项。 */
data class MediaPickIdentity(
    val source: String = "",
    val digest: String = "",
) {
    fun matches(other: MediaPickIdentity): Boolean {
        if (source.isNotBlank() && source == other.source) return true
        if (digest.isNotBlank() && digest == other.digest) return true
        return false
    }
}

data class MediaMergeResult(
    val uris: List<Uri>,
    val identities: List<MediaPickIdentity>,
    val skipped: Int,
    val duplicateUris: Set<Uri> = emptySet(),
)

fun duplicateMediaNotice(skipped: Int): String? = when {
    skipped > 0 -> "已过滤本次添加中重复的照片或视频（共${skipped}项）"
    else -> null
}

fun mediaPickIdentity(context: Context, uri: Uri, known: MediaPickIdentity = MediaPickIdentity()): MediaPickIdentity {
    val source = known.source.ifBlank {
        if (uri.scheme == "file") "" else uri.toString()
    }
    val digest = known.digest.ifBlank { mediaContentDigest(context, uri) }
    return MediaPickIdentity(source = source, digest = digest)
}

fun mediaContentDigest(context: Context, uri: Uri): String {
    return openMediaStream(context, uri).use { digestMedia(it) }
}

/** 保存草稿时对实际落盘的字节计算摘要，避免再次打开相册或沿用过期摘要。 */
internal fun digestMedia(input: InputStream, copyTo: OutputStream? = null): String {
    val digest = MessageDigest.getInstance("SHA-256")
    val buffer = ByteArray(64 * 1024)
    var hasContent = false
    while (true) {
        val read = input.read(buffer)
        if (read == -1) break
        if (read <= 0) throw IOException("无法读取所选照片或视频")
        copyTo?.write(buffer, 0, read)
        digest.update(buffer, 0, read)
        hasContent = true
    }
    if (!hasContent) throw IOException("所选照片或视频为空")
    return digest.digest().joinToString("") { byte -> "%02x".format(byte) }
}

fun mergeMediaPicks(
    context: Context,
    existingUris: List<Uri>,
    existingIdentities: List<MediaPickIdentity>,
    incoming: List<Uri>,
    limit: Int,
): MediaMergeResult {
    val uris = existingUris.toMutableList()
    val identities = existingUris.mapIndexed { index, uri ->
        mediaPickIdentity(context, uri, existingIdentities.getOrElse(index) { MediaPickIdentity() })
    }.toMutableList()
    var skipped = 0
    val duplicateUris = linkedSetOf<Uri>()
    for (uri in incoming) {
        if (uris.size >= limit) break
        val sameUriIndex = uris.indexOf(uri)
        if (sameUriIndex >= 0) {
            skipped += 1
            duplicateUris += uris[sameUriIndex]
            continue
        }
        val sameSourceIndex = identities.indexOfFirst { it.source == uri.toString() && it.source.isNotBlank() }
        if (sameSourceIndex >= 0) {
            skipped += 1
            duplicateUris += uris[sameSourceIndex]
            continue
        }
        val identity = mediaPickIdentity(context, uri)
        val sameIdentityIndex = identities.indexOfFirst { it.matches(identity) }
        if (sameIdentityIndex >= 0) {
            skipped += 1
            duplicateUris += uris[sameIdentityIndex]
            continue
        }
        uris += uri
        identities += identity
    }
    return MediaMergeResult(uris, identities, skipped, duplicateUris)
}

internal fun openMediaStream(context: Context, uri: Uri): InputStream {
    if (uri.scheme == "file") {
        val path = uri.path ?: throw IOException("无法读取所选照片或视频")
        return File(path).inputStream()
    }
    return context.contentResolver.openInputStream(uri) ?: throw IOException("无法读取所选照片或视频")
}
