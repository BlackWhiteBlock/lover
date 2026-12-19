package com.lover.app.core.media

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import dagger.hilt.android.qualifiers.ApplicationContext
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import java.nio.file.StandardCopyOption.REPLACE_EXISTING
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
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
        val identities: List<MediaPickIdentity> = emptyList(),
        val requestId: String = "",
    )

    // 仅同一账号的编辑串行。上传目录的占用和移出另用短锁，释放任务不等媒体复制。
    private class Account {
        val busy = mutableSetOf<String>()
    }

    private val accounts = ConcurrentHashMap<String, Account>()
    private fun account(userId: String) = accounts.computeIfAbsent(sanitize(userId)) { Account() }

    fun load(userId: String): Draft? = synchronized(account(userId)) {
        val dir = directory(userId)
        read(dir) ?: reclaimIdle(userId, dir)
    }

    /** 同一个编辑事务内落盘并接管，不让自动保存插入两步之间。 */
    fun prepareUpload(
        userId: String,
        jobId: String,
        caption: String,
        date: String,
        uris: List<Uri>,
    ): Draft? = synchronized(account(userId)) {
        if (uris.isEmpty()) return@synchronized null
        val dest = uploadDestination(userId, jobId)
        val draft = write(directory(userId), caption.trim(), date, uris, emptyList(), jobId)
        moveToJob(userId, dest, draft)
    }

    fun adopt(userId: String, jobId: String): Draft? = synchronized(account(userId)) {
        val dir = directory(userId)
        val draft = read(dir) ?: return@synchronized null
        val dest = uploadDestination(userId, jobId)
        val adopted = draft.withRequestId(dir, jobId)
        moveToJob(userId, dest, adopted)
    }

    private fun uploadDestination(userId: String, jobId: String): File {
        require(jobId.isNotBlank()) { "缺少上传任务编号" }
        val dest = jobDirectory(userId, jobId)
        val root = checkNotNull(dest.parentFile)
        check(root.isDirectory || root.mkdirs()) { "无法创建上传目录" }
        check(!dest.exists()) { "上传任务已存在" }
        return dest
    }

    private fun moveToJob(userId: String, dest: File, draft: Draft): Draft {
        val adopted = draft.relocated(dest)
        val busy = account(userId).busy
        synchronized(busy) {
            check(directory(userId).renameTo(dest)) { "无法开始上传，草稿已保留" }
            busy += dest.name
        }
        return adopted
    }

    /** 会话结束时只撤销占用。原账号再次登录后可按原请求号恢复。 */
    fun markIdle(userId: String, jobId: String) {
        val busy = account(userId).busy
        synchronized(busy) { busy.remove(sanitize(jobId)) }
    }

    fun release(userId: String, jobId: String) {
        val busy = account(userId).busy
        val dir = jobDirectory(userId, jobId)
        val retired = synchronized(busy) {
            val moved = retire(dir)
            busy -= dir.name
            moved
        }
        retired?.deleteRecursively()
    }

    /** 把当前编辑写进草稿。没有文字也没有媒体时删掉草稿并返回 null。 */
    fun save(
        userId: String,
        caption: String,
        date: String,
        uris: List<Uri>,
        identities: List<MediaPickIdentity> = emptyList(),
    ): Draft? = synchronized(account(userId)) {
        val trimmed = caption.trim()
        if (trimmed.isEmpty() && uris.isEmpty()) {
            discard(userId)
            return@synchronized null
        }
        write(directory(userId), trimmed, date, uris, identities)
    }

    private fun write(
        dir: File,
        caption: String,
        date: String,
        uris: List<Uri>,
        identities: List<MediaPickIdentity>,
        jobId: String = "",
    ): Draft {
        require(uris.distinct().size == uris.size) { "请移除重复的照片或视频" }
        check(dir.isDirectory || dir.mkdirs()) { "无法创建草稿目录" }
        val previous = read(dir)
        val existing = previous?.uris.orEmpty().zip(previous?.identities.orEmpty()).toMap()
        val created = mutableListOf<File>()
        val saved = try {
            val kept = mutableListOf<Uri>()
            val keptIdentities = mutableListOf<MediaPickIdentity>()
            uris.forEachIndexed { index, uri ->
                val stored = existing[uri]
                if (stored != null) {
                    kept += uri
                    keptIdentities += stored
                } else {
                    val file = File(dir, "${UUID.randomUUID()}${extension(uri)}")
                    created += file
                    val digest = openMediaStream(context, uri).use { input ->
                        file.outputStream().use { output ->
                            digestMedia(input, output).also { output.fd.sync() }
                        }
                    }
                    val source = identities.getOrNull(index)?.source.orEmpty().ifBlank {
                        if (uri.scheme == "file") "" else uri.toString()
                    }
                    kept += Uri.fromFile(file)
                    keptIdentities += MediaPickIdentity(source, digest)
                }
            }
            val next = Draft(caption, date, kept, keptIdentities)
            val requestId = previous.requestIdFor(next, jobId)
            next.copy(requestId = requestId).also { writeManifest(dir, it) }
        } catch (error: Exception) {
            created.forEach { mediaResult { it.delete() } }
            throw error
        }
        // 只有新清单原子替换成功后才允许回收上一版引用的文件。
        val keep = saved.uris.toSet()
        previous?.uris?.filterNot { it in keep }?.forEach { uri ->
            uri.path?.let { path -> mediaResult { File(path).delete() } }
        }
        return saved
    }

    private fun writeManifest(dir: File, draft: Draft) {
        val items = JSONArray()
        draft.uris.forEachIndexed { index, uri ->
            val identity = draft.identities[index]
            items.put(
                JSONObject()
                    .put("name", uri.lastPathSegment)
                    .put("source", identity.source)
                    .put("digest", identity.digest),
            )
        }
        writeDraftManifest(
            File(dir, MANIFEST),
            JSONObject()
                .put("caption", draft.caption)
                .put("date", draft.date)
                .put("requestId", draft.requestId)
                .put("items", items)
                .toString(),
        )
    }

    fun discard(userId: String) {
        val retired = synchronized(account(userId)) { retire(directory(userId)) }
        retired?.deleteRecursively()
    }

    private fun retire(dir: File): File? {
        if (!dir.exists()) return null
        val retired = File(context.filesDir, ".removed-${UUID.randomUUID()}")
        check(dir.renameTo(retired)) { "无法移除草稿" }
        return retired
    }

    private fun extension(uri: Uri): String {
        cleanExtension(uri.lastPathSegment)?.let { return ".$it" }
        val displayName = mediaResult {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst() && !cursor.isNull(0)) cursor.getString(0) else null
                }
        }.getOrNull()
        cleanExtension(displayName)?.let { return ".$it" }
        val mime = mediaResult { context.contentResolver.getType(uri) }.getOrNull()?.lowercase()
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
        if (!manifest.exists()) return null
        // 不完整的清单不能当作空草稿或部分成功，否则下次自动保存会永久丢掉其余项。
        val json = JSONObject(manifest.readText())
        val caption = json.getString("caption")
        val date = json.optString("date")
        val items = json.getJSONArray("items")
        val uris = mutableListOf<Uri>()
        val identities = mutableListOf<MediaPickIdentity>()
        for (index in 0 until items.length()) {
            val item = items.getJSONObject(index)
            val name = item.getString("name")
            check(name.isNotBlank() && '/' !in name && '\\' !in name && name != MANIFEST) { "草稿文件名无效" }
            val file = File(dir, name)
            check(file.isFile && file.length() > 0L) { "草稿里的照片或视频读取失败" }
            val uri = Uri.fromFile(file)
            check(uri !in uris) { "草稿里存在重复文件" }
            uris += uri
            identities += mediaPickIdentity(
                context,
                uri,
                MediaPickIdentity(item.optString("source"), item.optString("digest")),
            )
        }
        check(caption.isNotBlank() || uris.isNotEmpty()) { "草稿内容不完整" }
        return Draft(caption, date, uris, identities, json.optString("requestId"))
    }

    private fun Draft.relocated(dir: File): Draft = copy(
        uris = uris.map { Uri.fromFile(File(dir, checkNotNull(it.lastPathSegment))) },
    )

    private fun Draft.withRequestId(dir: File, fallback: String): Draft {
        if (requestId.isNotBlank()) return this
        return copy(requestId = fallback).also { writeManifest(dir, it) }
    }

    private fun reclaimIdle(userId: String, dir: File): Draft? {
        val busy = account(userId).busy
        val occupied = synchronized(busy) { busy.toSet() }
        val idle = uploadsRoot(userId).listFiles()
            ?.filter { it.isDirectory && it.name !in occupied && File(it, MANIFEST).isFile }
            ?.maxByOrNull { it.lastModified() }
            ?: return null
        // 旧版本任务未写 requestId；在移出任务目录之前持久化原任务号。
        val draft = checkNotNull(read(idle)).withRequestId(idle, idle.name).relocated(dir)
        dir.parentFile?.mkdirs()
        val orphan = retire(dir)
        if (!idle.renameTo(dir)) {
            orphan?.renameTo(dir)
            error("无法恢复上传草稿")
        }
        orphan?.deleteRecursively()
        return draft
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

    private companion object {
        const val MANIFEST = "manifest.json"
    }
}

/** 去重键按提交内容继承，不能用相册地址判断：同一地址可能已经换了内容。 */
internal fun MediaDraftStore.Draft?.requestIdFor(next: MediaDraftStore.Draft, jobId: String): String {
    if (this == null || requestId.isBlank() || caption.trim() != next.caption.trim() ||
        date != next.date || identities.size != next.identities.size
    ) return jobId
    for (index in identities.indices) {
        val digest = identities[index].digest
        if (digest.isBlank() || digest != next.identities[index].digest) return jobId
    }
    return requestId
}

internal fun writeDraftManifest(
    manifest: File,
    contents: String,
    replace: (File, File) -> Unit = { from, to ->
        Files.move(from.toPath(), to.toPath(), ATOMIC_MOVE, REPLACE_EXISTING)
    },
) {
    val temp = File.createTempFile("manifest-", ".tmp", manifest.parentFile)
    try {
        temp.outputStream().use { output ->
            output.write(contents.toByteArray(Charsets.UTF_8))
            output.fd.sync()
        }
        replace(temp, manifest)
    } catch (error: Exception) {
        mediaResult { temp.delete() }
        throw error
    }
}
