package com.lover.app.core.data

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import java.security.KeyStoreException
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class SessionStateCipher @Inject constructor() {
    fun encrypt(plainText: String): String = AesGcmSessionCodec.encrypt(plainText, getOrCreateKey())

    fun decrypt(value: String): String? = AesGcmSessionCodec.decrypt(value, getOrCreateKey())

    private fun getOrCreateKey(): SecretKey {
        val keyStore = KeyStore.getInstance(ANDROID_KEY_STORE).apply { load(null) }
        if (keyStore.containsAlias(KEY_ALIAS)) {
            repeat(3) { attempt ->
                (keyStore.getKey(KEY_ALIAS, null) as? SecretKey)?.let { return it }
                if (attempt < 2) Thread.sleep(80L * (attempt + 1))
            }
            // 别名还在却暂时读不出密钥时，不能重新生成。新密钥会让原来的登录记录永远解不开。
            throw KeyStoreException("session key unavailable")
        }

        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEY_STORE).run {
            init(
                KeyGenParameterSpec.Builder(
                    KEY_ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            generateKey()
        }
    }

    companion object {
        private const val ANDROID_KEY_STORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "lover_session_state_v1"
    }
}

internal object AesGcmSessionCodec {
    private const val TRANSFORMATION = "AES/GCM/NoPadding"
    private const val VERSION = "enc_v1"
    private const val IV_SIZE_BYTES = 12
    private const val TAG_SIZE_BITS = 128

    fun encrypt(plainText: String, key: SecretKey): String {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        // AndroidKeyStore 要求由 Cipher 生成随机 IV，拒绝调用方传入 IV。
        cipher.init(Cipher.ENCRYPT_MODE, key)
        val iv = cipher.iv
        require(iv.size == IV_SIZE_BYTES)
        val encrypted = cipher.doFinal(plainText.toByteArray(Charsets.UTF_8))
        val payload = iv + encrypted
        return "$VERSION:${Base64.getEncoder().encodeToString(payload)}"
    }

    fun decrypt(value: String, key: SecretKey): String? {
        if (!value.startsWith("$VERSION:")) return null
        return runCatching {
            val payload = Base64.getDecoder().decode(value.substringAfter(':'))
            require(payload.size > IV_SIZE_BYTES)
            val iv = payload.copyOfRange(0, IV_SIZE_BYTES)
            val encrypted = payload.copyOfRange(IV_SIZE_BYTES, payload.size)
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_SIZE_BITS, iv))
            cipher.doFinal(encrypted).toString(Charsets.UTF_8)
        }.getOrNull()
    }
}
