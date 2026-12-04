package com.lover.app.core.network

import com.lover.app.core.data.AuthSessionStore
import com.lover.app.core.data.SessionTokens
import com.lover.app.core.model.RefreshRequest
import com.lover.app.core.model.TokenResponse
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test
import retrofit2.HttpException

class TokenAuthenticatorTest {
    @Test
    fun `parallel unauthorized responses share one token refresh`() {
        val store = FakeSessionStore()
        val refreshCalls = AtomicInteger()
        val authenticator = TokenAuthenticator(
            store,
            refreshApi {
                refreshCalls.incrementAndGet()
                TokenResponse("new-access", "new-refresh", "Bearer", "15m")
            },
        )
        val start = CountDownLatch(1)
        val executor = Executors.newFixedThreadPool(2)

        val results = List(2) {
            executor.submit<Request?> {
                start.await()
                authenticator.authenticate(null, unauthorizedResponse("old-access"))
            }
        }
        start.countDown()

        assertEquals(
            listOf("Bearer new-access", "Bearer new-access"),
            results.map { it.get(2, TimeUnit.SECONDS)?.header("Authorization") },
        )
        assertEquals(1, refreshCalls.get())
        assertEquals(SessionTokens("new-access", "new-refresh"), store.sessionTokens)
        executor.shutdownNow()
    }

    @Test
    fun `temporary refresh failure keeps session and surfaces io error`() {
        val store = FakeSessionStore()
        val authenticator = TokenAuthenticator(
            store,
            refreshApi {
                throw HttpException(
                    retrofit2.Response.error<TokenResponse>(
                        503,
                        "unavailable".toResponseBody("text/plain".toMediaType()),
                    ),
                )
            },
        )

        assertThrows(IOException::class.java) {
            authenticator.authenticate(null, unauthorizedResponse("old-access"))
        }
        assertEquals(SessionTokens("old-access", "old-refresh"), store.sessionTokens)
        assertEquals(0, store.clearCount)
    }

    @Test
    fun `invalid refresh token clears matching session`() {
        val store = FakeSessionStore()
        val authenticator = TokenAuthenticator(
            store,
            refreshApi {
                throw HttpException(
                    retrofit2.Response.error<TokenResponse>(
                        401,
                        "invalid".toResponseBody("text/plain".toMediaType()),
                    ),
                )
            },
        )

        assertNull(authenticator.authenticate(null, unauthorizedResponse("old-access")))
        assertEquals(SessionTokens(null, null), store.sessionTokens)
        assertEquals(1, store.clearCount)
    }

    @Test
    fun `missing bearer still refreshes the stored session`() {
        val store = FakeSessionStore()
        val authenticator = TokenAuthenticator(
            store,
            refreshApi {
                TokenResponse("new-access", "new-refresh", "Bearer", "15m")
            },
        )
        val request = Request.Builder()
            .url("https://api.lover.example/api/me")
            .build()
        val response = Response.Builder()
            .request(request)
            .protocol(Protocol.HTTP_1_1)
            .code(401)
            .message("Unauthorized")
            .build()

        val retry = authenticator.authenticate(null, response)

        assertEquals("Bearer new-access", retry?.header("Authorization"))
        assertEquals(SessionTokens("new-access", "new-refresh"), store.sessionTokens)
    }

    @Test
    fun `refresh finishing after logout cannot restore tokens`() {
        val store = FakeSessionStore()
        val authenticator = TokenAuthenticator(
            store,
            refreshApi {
                store.logout()
                TokenResponse("late-access", "late-refresh", "Bearer", "15m")
            },
        )

        assertNull(authenticator.authenticate(null, unauthorizedResponse("old-access")))
        assertEquals(SessionTokens(null, null), store.sessionTokens)
    }

    private fun unauthorizedResponse(token: String): Response {
        val request = Request.Builder()
            .url("https://api.lover.example/api/me")
            .header("Authorization", "Bearer $token")
            .build()
        return Response.Builder()
            .request(request)
            .protocol(Protocol.HTTP_1_1)
            .code(401)
            .message("Unauthorized")
            .build()
    }

    private fun refreshApi(block: suspend (RefreshRequest) -> TokenResponse): RefreshApi =
        object : RefreshApi {
            override suspend fun refresh(request: RefreshRequest): TokenResponse = block(request)
        }

    private class FakeSessionStore : AuthSessionStore {
        private var tokens = SessionTokens("old-access", "old-refresh")
        var clearCount = 0
            private set

        override val sessionTokens: SessionTokens
            @Synchronized get() = tokens

        override suspend fun rotateTokens(
            expectedRefreshToken: String,
            accessToken: String,
            refreshToken: String,
        ): Boolean = synchronized(this) {
            if (tokens.refreshToken != expectedRefreshToken) return@synchronized false
            tokens = SessionTokens(accessToken, refreshToken)
            true
        }

        override suspend fun clearSessionIfMatches(
            accessToken: String?,
            refreshToken: String?,
        ): Boolean = synchronized(this) {
            if (accessToken != null && tokens.accessToken != accessToken) return@synchronized false
            if (refreshToken != null && tokens.refreshToken != refreshToken) return@synchronized false
            tokens = SessionTokens(null, null)
            clearCount++
            true
        }

        @Synchronized
        fun logout() {
            tokens = SessionTokens(null, null)
        }
    }
}
