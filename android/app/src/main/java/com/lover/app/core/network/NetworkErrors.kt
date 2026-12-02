package com.lover.app.core.network

import com.lover.app.BuildConfig
import com.lover.app.core.model.ApiErrorEnvelope
import java.io.IOException
import kotlinx.serialization.json.Json
import retrofit2.HttpException

class BackendException(
    val code: String,
    override val message: String,
    cause: Throwable? = null,
) : Exception(message, cause)

fun Throwable.isUnauthorized(): Boolean {
    val code = (this as? BackendException)?.code
    if (code == "UNAUTHORIZED" || code == "HTTP_401") return true
    val message = this.message.orEmpty()
    return message.contains("令牌") ||
        message.contains("过期") ||
        message.contains("请先登录") ||
        message.contains("会话已失效")
}

fun Throwable.toUserFacing(json: Json): BackendException = when (this) {
    is BackendException -> this
    is HttpException -> {
        val rawBody = response()?.errorBody()?.string().orEmpty()
        val parsed = rawBody
            .takeIf { it.isNotBlank() }
            ?.let { body -> runCatching { json.decodeFromString<ApiErrorEnvelope>(body) }.getOrNull() }
        val request = response()?.raw()?.request
        val target = request?.url?.let { "${it.host}${it.encodedPath}" }.orEmpty()
        val detail = failureDetail(request?.method.orEmpty(), target, rawBody)
        val headline = parsed?.error?.message ?: "服务器请求失败（${code()}）"
        BackendException(
            code = parsed?.error?.code ?: "HTTP_${code()}",
            message = if (detail.isBlank()) headline else "$headline\n$detail",
            cause = this,
        )
    }
    is IOException -> BackendException(
        code = "NETWORK_ERROR",
        message = buildString {
            append("无法连接服务器")
            if (BuildConfig.DEBUG) {
                append('\n')
                append(BuildConfig.API_BASE_URL.trimEnd('/'))
                append('\n')
                append(message ?: javaClass.simpleName)
            } else {
                append("，请检查网络与后端地址")
            }
        },
        cause = this,
    )
    else -> BackendException("CLIENT_ERROR", message ?: "操作失败", this)
}

private fun failureDetail(method: String, target: String, body: String): String {
    val where = listOf(method, target).filter { it.isNotBlank() }.joinToString(" ")
    val text = body
        .replace(Regex("<[^>]+>"), " ")
        .replace(Regex("\\s+"), " ")
        .trim()
        .take(120)
    return listOf(where, text).filter { it.isNotBlank() }.joinToString("\n")
}
