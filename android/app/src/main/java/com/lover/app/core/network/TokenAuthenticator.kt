package com.lover.app.core.network

import com.lover.app.core.data.AuthSessionStore
import com.lover.app.core.model.RefreshRequest
import java.io.IOException
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.runBlocking
import okhttp3.Authenticator
import okhttp3.Request
import okhttp3.Response
import okhttp3.Route
import retrofit2.HttpException

@Singleton
class TokenAuthenticator @Inject constructor(
    private val tokenStore: AuthSessionStore,
    private val refreshApi: RefreshApi,
) : Authenticator {
    private val refreshLock = Any()

    override fun authenticate(route: Route?, response: Response): Request? {
        val failedToken = response.request.bearerToken()
        if (responseCount(response) >= 2) {
            android.util.Log.w("LoverSession", "刷新重试后仍未授权")
            failedToken?.let { clearMatchingSession(accessToken = it) }
            return null
        }
        if (failedToken == null) return null

        return synchronized(refreshLock) {
            val current = tokenStore.sessionTokens
            val latestAccess = current.accessToken
            // 其他请求已完成刷新：直接用新 access token 重试
            if (!latestAccess.isNullOrBlank() && latestAccess != failedToken) {
                return@synchronized retry(response.request, latestAccess)
            }

            val refreshToken = current.refreshToken
            if (refreshToken.isNullOrBlank()) {
                clearMatchingSession(accessToken = failedToken)
                return@synchronized null
            }

            runBlocking {
                try {
                    refreshApi.refresh(RefreshRequest(refreshToken))
                        .let { refreshed ->
                            val rotated = tokenStore.rotateTokens(
                                expectedRefreshToken = refreshToken,
                                accessToken = refreshed.accessToken,
                                refreshToken = refreshed.refreshToken,
                            )
                            if (rotated) {
                                retry(response.request, refreshed.accessToken)
                            } else {
                                // 登出或另一轮刷新已先完成，绝不把迟到结果写回。
                                tokenStore.sessionTokens.accessToken
                                    ?.takeIf { it != failedToken }
                                    ?.let { retry(response.request, it) }
                            }
                        }
                } catch (error: Throwable) {
                    if (error.isPermanentRefreshFailure()) {
                        val code = (error as? HttpException)?.code()
                        android.util.Log.w("LoverSession", "刷新被拒绝 HTTP $code ${error.message}")
                        tokenStore.clearSessionIfMatches(
                            accessToken = failedToken,
                            refreshToken = refreshToken,
                        )
                        null
                    } else {
                        // 暂时性刷新故障必须保留本地会话，并以网络错误结束原请求；
                        // 否则原始 401 会被上层误判为会话永久失效。
                        throw IOException("暂时无法刷新会话", error)
                    }
                }
            }
        }
    }

    private fun clearMatchingSession(accessToken: String) {
        runBlocking { tokenStore.clearSessionIfMatches(accessToken = accessToken) }
    }

    private fun retry(request: Request, token: String): Request =
        request.newBuilder().header("Authorization", "Bearer $token").build()

    private fun Request.bearerToken(): String? =
        header("Authorization")
            ?.removePrefix("Bearer ")
            ?.trim()
            ?.takeIf { it.isNotEmpty() }

    private fun Throwable.isPermanentRefreshFailure(): Boolean =
        this is HttpException && code() in setOf(400, 401, 403, 422)

    private fun responseCount(response: Response): Int {
        var count = 1
        var prior = response.priorResponse
        while (prior != null) {
            count++
            prior = prior.priorResponse
        }
        return count
    }
}
