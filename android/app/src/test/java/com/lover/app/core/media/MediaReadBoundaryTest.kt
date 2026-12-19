package com.lover.app.core.media

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import kotlinx.coroutines.CancellationException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class MediaReadBoundaryTest {
    @Test
    fun `copy and picker compute the same identity across multiple buffers`() {
        val bytes = ByteArray(131_073) { it.toByte() }
        val out = ByteArrayOutputStream()
        val copied = digestMedia(bytes.inputStream(), out)
        assertArrayEquals(bytes, out.toByteArray())
        assertEquals(digestMedia(bytes.inputStream()), copied)
        assertEquals(64, copied.length)
    }

    @Test
    fun `empty or interrupted reads never produce a usable identity`() {
        assertThrows(IOException::class.java) { digestMedia(byteArrayOf().inputStream()) }
        val broken = object : InputStream() {
            private var first = true
            override fun read(): Int {
                if (!first) throw IOException("媒体读取中断")
                first = false
                return 42
            }
        }
        assertTrue(mediaResult { digestMedia(broken) }.exceptionOrNull() is IOException)
        assertTrue(mediaResult<Unit> { throw SecurityException() }.isFailure)
    }

    @Test
    fun `cancellation is propagated instead of being shown as an editor error`() {
        val cancelled = CancellationException("编辑页已关闭")
        val failure = assertThrows(CancellationException::class.java) {
            mediaResult<Unit> { throw cancelled }
        }
        assertSame(cancelled, failure)
    }
}
