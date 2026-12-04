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
        if (responseCount(response) >= 2) {
            log("刷新重试后仍未授权，保留本地登录")
            return null
        }
        // 访问令牌由网络拦截器写入。OkHttp 回传给 Authenticator 的 request
        // 是桥接层看到的请求，上面没有这枚令牌。
        val headerToken = response.request.bearerToken()

        return synchronized(refreshLock) {
            val current = tokenStore.sessionTokens
            val failedToken = headerToken ?: current.accessToken
            if (failedToken.isNullOrBlank()) {
                log("没有访问令牌，保留本地登录")
                return@synchronized null
            }
            val latestAccess = current.accessToken
            // 其他请求已完成刷新：直接用新 access token 重试。
            // 请求头里看不到旧令牌时，无法判断这次 401 用的是哪一枚，必须走刷新。
            if (!headerToken.isNullOrBlank() && !latestAccess.isNullOrBlank() && latestAccess != headerToken) {
                return@synchronized retry(response.request, latestAccess)
            }

            val refreshToken = current.refreshToken
            if (refreshToken.isNullOrBlank()) {
                log("没有刷新令牌，保留本地登录")
                return@synchronized null
            }
            if (headerToken == null) {
                log("响应未带访问令牌，改用本地令牌刷新")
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
                                log("会话已刷新")
                                retry(response.request, refreshed.accessToken)
                            } else {
                                // 登出或另一轮刷新已先完成，绝不把迟到结果写回。
                                val newer = tokenStore.sessionTokens.accessToken
                                    ?.takeIf { it != failedToken }
                                if (newer == null) {
                                    log("刷新结果未写入，保留本地登录")
                                    null
                                } else {
                                    retry(response.request, newer)
                                }
                            }
                        }
                } catch (error: Throwable) {
                    if (error.isPermanentRefreshFailure()) {
                        val code = (error as? HttpException)?.code()
                        log("刷新被拒绝 HTTP $code ${error.message}")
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

    private fun log(message: String) {
        runCatching { android.util.Log.w("LoverSession", message) }
    }

    private fun retry(request: Request, token: String): Request =
        request.newBuilder().header("Authorization", "Bearer $token").build()

    private fun Request.bearerToken(): String? =
        header("Authorization")
            ?.removePrefix("Bearer ")
            ?.trim()
            ?.takeIf { it.isNotEmpty() }

    private fun Throwable.isPermanentRefreshFailure(): Boolean =
        this is HttpException && code() in setOf(401, 403)

    private fun responseCount(response: Response): Int {
        var count = 1
        var prior = response.priorResponse
        while (prior != null) {
            if (prior.code == 401) count++
            prior = prior.priorResponse
        }
        return count
    }
}
