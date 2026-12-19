package com.lover.app.core.network

import com.lover.app.core.model.TokenAssetResponse
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import okhttp3.Call
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import okio.Buffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class AssetUploaderTest {
    private val uploader = AssetUploader(OkHttpClient(), Json)
    private val bytes = "image-bytes".encodeToByteArray()

    @Test
    fun `cancelling the upload cancels the active storage request`() = runBlocking {
        val started = CompletableDeferred<Call>()
        val release = CountDownLatch(1)
        val client = OkHttpClient.Builder().addInterceptor {
            started.complete(it.call())
            release.await(5, TimeUnit.SECONDS)
            throw IOException("closed")
        }.build()
        try {
            val job = launch {
                AssetUploader(client, Json).upload(grant("local"), "photo.jpg", bytes.toRequestBody())
            }
            val call = withTimeout(5000) { started.await() }
            job.cancelAndJoin()
            assertTrue(call.isCanceled())
        } finally {
            release.countDown()
            client.dispatcher.executorService.shutdown()
        }
    }

    @Test
    fun `local upload uses only storage bearer token`() {
        val request = uploader.buildRequest(
            grant(provider = "local", uploadToken = "local-storage-token"),
            "photo.jpg",
            bytes.toRequestBody("image/jpeg".toMediaType()),
        )

        assertEquals("Bearer local-storage-token", request.header("Authorization"))
        assertTrue(body(request).contains("name=\"file\"; filename=\"photo.jpg\""))
        assertTrue(!body(request).contains("lover-access-token"))
    }

    @Test
    fun `qiniu upload has fields and no authorization header`() {
        val request = uploader.buildRequest(
            grant(
                provider = "qiniu",
                uploadToken = "qiniu-upload-token",
                uploadFields = mapOf("key" to "couples/space/photo.jpg", "x:trace" to "trace-value"),
            ),
            "photo.jpg",
            bytes.toRequestBody("image/jpeg".toMediaType()),
        )
        val body = body(request)

        assertNull(request.header("Authorization"))
        assertTrue(body.contains("name=\"token\""))
        assertTrue(body.contains("qiniu-upload-token"))
        assertTrue(body.contains("name=\"key\""))
        assertTrue(body.contains("couples/space/photo.jpg"))
        assertTrue(body.contains("name=\"x:trace\""))
        assertTrue(body.contains("name=\"file\"; filename=\"photo.jpg\""))
    }

    @Test
    fun `unknown provider is rejected before network request`() {
        assertThrows(BackendException::class.java) {
            uploader.buildRequest(
                grant(provider = "unknown"),
                "photo.jpg",
                bytes.toRequestBody("image/jpeg".toMediaType()),
            )
        }
    }

    private fun grant(
        provider: String,
        uploadToken: String = "upload-token",
        uploadFields: Map<String, String> = emptyMap(),
    ) = TokenAssetResponse(
        assetId = "asset-id",
        provider = provider,
        uploadToken = uploadToken,
        uploadUrl = "https://upload.example.test/",
        objectKey = "couples/space/photo.jpg",
        uploadFields = uploadFields,
        expiresIn = 600,
    )

    private fun body(request: okhttp3.Request): String =
        Buffer().also { request.body!!.writeTo(it) }.readUtf8()
}
