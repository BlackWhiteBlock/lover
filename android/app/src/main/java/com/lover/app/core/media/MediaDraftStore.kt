package com.lover.app.core.media

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import java.util.UUID
import javax.inject.Inject
import javax.inject.Singleton
import org.json.JSONArray
import org.json.JSONObject

/**
 * 新建时光的一份本地草稿。媒体复制到应用目录，避免相册地址在下次打开时失效。
 * 每个账号一份；发布成功或点「放弃」后整份删除。
 */
@Singleton
class MediaDraftStore @Inject constructor(
    @ApplicationContext private val context: Context,
) {
    data class Draft(
        val caption: String,
        val date: String,
        val uris: List<Uri>,
    )

    @Synchronized
    fun load(userId: String): Draft? {
        val dir = directory(userId)
        val manifest = File(dir, MANIFEST)
        if (!manifest.isFile) return null
        val json = runCatching { JSONObject(manifest.readText()) }.getOrNull() ?: return null
        val caption = json.optString("caption")
        val date = json.optString("date")
        val items = json.optJSONArray("items") ?: JSONArray()
        val uris = buildList {
            for (index in 0 until items.length()) {
                val name = items.optJSONObject(index)?.optString("name").orEmpty()
                if (name.isBlank() || name.contains('/') || name.contains('\\')) continue
                val file = File(dir, name)
                if (file.isFile) add(Uri.fromFile(file))
            }
        }
        if (caption.isBlank() && uris.isEmpty()) {
            discard(userId)
            return null
        }
        return Draft(caption, date, uris)
    }

    /** 把当前编辑写进草稿。没有文字也没有媒体时删掉草稿并返回 null。 */
    @Synchronized
    fun save(userId: String, caption: String, date: String, uris: List<Uri>): Draft? {
        val trimmed = caption.trim()
        if (trimmed.isEmpty() && uris.isEmpty()) {
            discard(userId)
            return null
        }
        val dir = directory(userId)
        dir.mkdirs()
        val kept = ArrayList<File>(uris.size)
        uris.forEach { uri ->
            val existing = fileInside(dir, uri)
            if (existing != null && existing.isFile) {
                kept += existing
            } else {
                kept += copyIn(dir, uri)
            }
        }
        val keepNames = kept.map { it.name }.toSet()
        dir.listFiles()?.forEach { file ->
            if (file.name != MANIFEST && file.name !in keepNames) file.delete()
        }
        val items = JSONArray()
        kept.forEach { file ->
            items.put(JSONObject().put("name", file.name))
        }
        File(dir, MANIFEST).writeText(
            JSONObject()
                .put("caption", trimmed)
                .put("date", date)
                .put("items", items)
                .toString(),
        )
        return Draft(trimmed, date, kept.map { Uri.fromFile(it) })
    }

    @Synchronized
    fun discard(userId: String) {
        directory(userId).deleteRecursively()
    }

    private fun copyIn(dir: File, uri: Uri): File {
        val name = "${UUID.randomUUID()}${extension(uri)}"
        val dest = File(dir, name)
        context.contentResolver.openInputStream(uri)?.use { input ->
            dest.outputStream().use { output -> input.copyTo(output) }
        } ?: throw IllegalStateException("无法读取所选照片或视频")
        if (!dest.isFile || dest.length() <= 0L) {
            dest.delete()
            throw IllegalStateException("无法保存所选照片或视频")
        }
        return dest
    }

    private fun fileInside(dir: File, uri: Uri): File? {
        if (uri.scheme != "file") return null
        val path = uri.path ?: return null
        val file = File(path)
        val base = dir.canonicalFile
        val target = runCatching { file.canonicalFile }.getOrNull() ?: return null
        var current: File? = target
        while (current != null) {
            if (current == base) return target
            current = current.parentFile
        }
        return null
    }

    private fun extension(uri: Uri): String {
        cleanExtension(uri.lastPathSegment)?.let { return ".$it" }
        val displayName = runCatching {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst() && !cursor.isNull(0)) cursor.getString(0) else null
                }
        }.getOrNull()
        cleanExtension(displayName)?.let { return ".$it" }
        val mime = runCatching { context.contentResolver.getType(uri) }.getOrNull()?.lowercase()
        val mapped = mime?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
            ?: when (mime) {
                "image/jpeg", "image/jpg" -> "jpg"
                "image/png" -> "png"
                "image/webp" -> "webp"
                "image/heic", "image/heif" -> "heic"
                "video/mp4" -> "mp4"
                "video/quicktime" -> "mov"
                "video/3gpp" -> "3gp"
                "video/3gpp2" -> "3g2"
                "video/webm" -> "webm"
                "video/x-matroska" -> "mkv"
                else -> null
            }
        return if (mapped.isNullOrBlank()) "" else ".$mapped"
    }

    private fun cleanExtension(name: String?): String? {
        val raw = name?.substringAfterLast('.', "")?.lowercase().orEmpty()
        if (raw.length !in 1..5 || raw.any { !it.isLetterOrDigit() }) return null
        if (raw.all { it.isDigit() }) return null
        return raw
    }

    private fun directory(userId: String): File {
        val safe = userId.replace(Regex("[^a-zA-Z0-9_-]"), "_").ifBlank { "local" }.take(80)
        return File(context.filesDir, "timeline-draft/$safe")
    }

    private companion object {
        const val MANIFEST = "manifest.json"
    }
}
