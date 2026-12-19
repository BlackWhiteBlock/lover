package com.lover.app.core.media

import com.lover.app.core.media.MediaDraftStore.Draft
import java.io.File
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class MediaDraftStoreTest {
    @get:Rule val folder = TemporaryFolder()

    private val restored = Draft(
        caption = "相遇",
        date = "2026-01-02",
        uris = emptyList(),
        identities = listOf(MediaPickIdentity("source-a", "a"), MediaPickIdentity("source-b", "b")),
        requestId = "original",
    )

    @Test
    fun `first publish and legacy drafts use the new job id`() {
        val legacy = restored.copy(requestId = "")
        val missing: Draft? = null
        assertEquals("new", missing.requestIdFor(legacy, "new"))
        assertEquals("new", legacy.requestIdFor(legacy, "new"))
        assertEquals("", legacy.requestIdFor(legacy, ""))
    }

    @Test
    fun `unchanged recovered job keeps its key through autosave and publication`() {
        val local = restored.copy(
            caption = "  相遇 ",
            identities = restored.identities.map { it.copy(source = "") },
            requestId = "",
        )
        val saved = local.copy(requestId = restored.requestIdFor(local, ""))
        assertEquals("original", saved.requestId)
        assertEquals("original", saved.requestIdFor(local, "new"))
    }

    @Test
    fun `changes to text date content order or count invalidate an old key`() {
        val originals = restored.identities
        listOf(
            restored.copy(caption = "重逢"),
            restored.copy(date = "2026-01-03"),
            restored.copy(identities = originals.reversed()),
            restored.copy(identities = originals.dropLast(1)),
            restored.copy(identities = listOf(originals.first().copy(digest = "c"), originals.last())),
        ).forEach { changed ->
            assertEquals("", restored.requestIdFor(changed, ""))
            assertEquals("new", restored.requestIdFor(changed, "new"))
        }
    }

    @Test
    fun `failed replacement leaves the complete last manifest and removes partial output`() {
        val manifest = File(folder.root, "manifest.json")
        writeDraftManifest(manifest, "旧草稿")
        assertThrows(IOException::class.java) {
            writeDraftManifest(manifest, "新草稿") { temp, target ->
                assertEquals(target.parentFile, temp.parentFile)
                assertEquals("新草稿", temp.readText())
                assertEquals("旧草稿", target.readText())
                throw IOException("模拟替换失败")
            }
        }
        assertEquals("旧草稿", manifest.readText())
        assertEquals(listOf(manifest), folder.root.listFiles()?.toList())
        writeDraftManifest(manifest, "再次保存")
        assertEquals("再次保存", manifest.readText())
    }
}
