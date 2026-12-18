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
        reclaimIdle(userId)
        val dir = directory(userId)
        val draft = read(dir)
        if (draft == null && File(dir, MANIFEST).isFile) discard(userId)
        return draft
    }

    /**
     * 把当前草稿目录交给一份上传任务。创建页之后不再恢复这批照片；
     * 任务还在时不会被 load 领回去。进程结束后，空闲任务会回到草稿。
     */
    @Synchronized
    fun adopt(userId: String, jobId: String): Draft? {
        val src = directory(userId)
        if (!File(src, MANIFEST).isFile) return null
        val dest = jobDirectory(userId, jobId)
        dest.parentFile?.mkdirs()
        if (dest.exists()) dest.deleteRecursively()
        if (!src.renameTo(dest)) {
            src.copyRecursively(dest, overwrite = true)
            src.deleteRecursively()
        }
        busyJobIds += sanitize(jobId)
        return read(dest)
    }

    @Synchronized
    fun release(userId: String, jobId: String) {
        val safe = sanitize(jobId)
        busyJobIds -= safe
        jobDirectory(userId, jobId).deleteRecursively()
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

    private fun read(dir: File): Draft? {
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
        if (caption.isBlank() && uris.isEmpty()) return null
        return Draft(caption, date, uris)
    }

    private fun reclaimIdle(userId: String) {
        val draft = directory(userId)
        if (File(draft, MANIFEST).isFile) return
        val idle = uploadsRoot(userId).listFiles()
            ?.filter { file ->
                file.isDirectory && file.name !in busyJobIds && File(file, MANIFEST).isFile
            }
            ?.maxByOrNull { it.lastModified() }
            ?: return
        draft.parentFile?.mkdirs()
        if (draft.exists()) draft.deleteRecursively()
        if (!idle.renameTo(draft)) {
            idle.copyRecursively(draft, overwrite = true)
            idle.deleteRecursively()
        }
    }

    private fun directory(userId: String): File {
        return File(context.filesDir, "timeline-draft/${sanitize(userId)}")
    }

    private fun jobDirectory(userId: String, jobId: String): File {
        return File(uploadsRoot(userId), sanitize(jobId))
    }

    private fun uploadsRoot(userId: String): File {
        return File(context.filesDir, "timeline-upload/${sanitize(userId)}")
    }

    private fun sanitize(value: String): String {
        return value.replace(Regex("[^a-zA-Z0-9_-]"), "_").ifBlank { "local" }.take(80)
    }

    private val busyJobIds = mutableSetOf<String>()

    private companion object {
        const val MANIFEST = "manifest.json"
    }
}
