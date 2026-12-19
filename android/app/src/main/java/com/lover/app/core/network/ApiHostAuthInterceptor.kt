package com.lover.app.core.network

import java.io.IOException
import okhttp3.HttpUrl
import okhttp3.Interceptor
import okhttp3.Request
import okhttp3.Response

/** 本地 OkHttp 标签，不发送给服务器；重试也必须属于原登录。 */
data class SessionFence(val epoch: Long)

/**
 * Adds Lover credentials only to the configured API origin. Any Authorization
 * header is stripped when a request is redirected or otherwise targets a
 * different origin.
 */
class ApiHostAuthInterceptor(
    private val apiBaseUrl: HttpUrl,
    private val sessionEpoch: () -> Long = { 0L },
    private val accessToken: () -> String?,
) : Interceptor {
    override fun intercept(chain: Interceptor.Chain): Response =
        chain.proceed(secureRequest(chain.request()))

    fun secureRequest(request: Request): Request {
        val builder = request.newBuilder()
        if (!isApiHost(request.url)) {
            return builder.removeHeader("Authorization").build()
        }
        val token = accessToken()?.trim().orEmpty()
        val fence = request.tag(SessionFence::class.java)
        if (fence != null && (fence.epoch != sessionEpoch() || token.isEmpty())) {
            throw IOException("登录状态已变更，请重新发起操作")
        }
        if (token.isNotEmpty()) {
            // 始终写入最新 access token，避免并行请求仍带着旧 Bearer
            builder.header("Authorization", "Bearer $token")
        } else {
            builder.removeHeader("Authorization")
        }
        return builder.build()
    }

    fun isApiHost(url: HttpUrl): Boolean =
        url.scheme == apiBaseUrl.scheme &&
            url.host == apiBaseUrl.host &&
            url.port == apiBaseUrl.port
}
