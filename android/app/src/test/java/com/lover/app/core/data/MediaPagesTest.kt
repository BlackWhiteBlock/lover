package com.lover.app.core.data

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MediaPagesTest {
    @Test
    fun `old year and old pagination cannot replace new items or cursor`() = runBlocking {
        val pages = MediaPages { 1L }
        val first = pages.first(2025, changeFilter = true)
        assertTrue(pages.commit(first, "2025-page2") {})
        val append = checkNotNull(pages.next())
        assertNull(pages.next())
        val earlier = pages.first(2024, changeFilter = true)
        val latest = pages.first(2026, changeFilter = true)
        assertTrue(pages.commit(latest, "2026-page2") {})
        assertFalse(pages.commit(earlier, "old") { error("stale filter") })
        assertFalse(pages.commit(append, "old") { error("stale append") })
        assertEquals(2026, pages.year.value)
        assertEquals("2026-page2", pages.next()?.cursor)
    }

    @Test
    fun `foreground refresh honors pending all-years selection and failure preserves cursor`() = runBlocking {
        val pages = MediaPages { 1L }
        pages.commit(pages.first(2025, changeFilter = true), "old") {}
        val all = pages.first(null, changeFilter = true)
        val refresh = pages.first()
        pages.finish(all)
        assertNull(refresh.year)
        assertNull(pages.next())
        pages.finish(refresh)
        assertEquals(2025, pages.year.value)
        assertEquals("old", pages.next()?.cursor)
    }

    @Test
    fun `session switch invalidates pending result even on same account`() = runBlocking {
        var epoch = 1L
        val pages = MediaPages { epoch }
        pages.commit(pages.first(2025, changeFilter = true), "old") {}
        val next = checkNotNull(pages.next())
        epoch++
        assertFalse(pages.commit(next, "a") { error("stale session") })
        assertNull(pages.next())
        assertNull(pages.year.value)
        assertFalse(pages.hasMore.value)
    }
}
