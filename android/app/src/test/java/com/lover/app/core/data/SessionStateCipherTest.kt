package com.lover.app.core.data

import javax.crypto.KeyGenerator
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SessionStateCipherTest {
    private val key = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()

    @Test
    fun `encrypted session does not expose sensitive state`() {
        val plainText = """{"accessToken":"secret-access","content":"private letter"}"""

        val encrypted = AesGcmSessionCodec.encrypt(plainText, key)

        assertTrue(encrypted.startsWith("enc_v1:"))
        assertFalse(encrypted.contains("secret-access"))
        assertFalse(encrypted.contains("private letter"))
        assertEquals(plainText, AesGcmSessionCodec.decrypt(encrypted, key))
    }

    @Test
    fun `tampered encrypted session is rejected`() {
        val encrypted = AesGcmSessionCodec.encrypt("sensitive", key)
        val replacement = if (encrypted.last() == 'A') 'B' else 'A'
        val tampered = encrypted.dropLast(1) + replacement

        assertNull(AesGcmSessionCodec.decrypt(tampered, key))
    }
}
