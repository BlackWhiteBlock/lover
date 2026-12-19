package com.lover.app.core.media

import android.content.Context
import android.net.Uri
import java.io.File
import java.io.InputStream
import java.security.MessageDigest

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
)

fun duplicateMediaNotice(skipped: Int): String? = when {
    skipped == 1 -> "这张照片或视频已经添加过了"
    skipped > 1 -> "有 $skipped 项已经添加过，没有重复加入"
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
    val digest = MessageDigest.getInstance("SHA-256")
    val opened = openMediaStream(context, uri) ?: return ""
    opened.use { input ->
        val buffer = ByteArray(64 * 1024)
        while (true) {
            val read = input.read(buffer)
            if (read <= 0) break
            digest.update(buffer, 0, read)
        }
    }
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
    for (uri in incoming) {
        if (uris.size >= limit) break
        val identity = mediaPickIdentity(context, uri)
        val duplicate = identities.any { it.matches(identity) } || uris.any { it == uri }
        if (duplicate) {
            skipped += 1
            continue
        }
        uris += uri
        identities += identity
    }
    return MediaMergeResult(uris, identities, skipped)
}

private fun openMediaStream(context: Context, uri: Uri): InputStream? {
    if (uri.scheme == "file") {
        val path = uri.path ?: return null
        return runCatching { File(path).inputStream() }.getOrNull()
    }
    return runCatching { context.contentResolver.openInputStream(uri) }.getOrNull()
}
