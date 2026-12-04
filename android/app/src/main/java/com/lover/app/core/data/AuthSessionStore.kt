package com.lover.app.core.data

import kotlinx.serialization.Serializable

@Serializable
data class SessionTokens(
    val accessToken: String?,
    val refreshToken: String?,
)

/**
 * TokenAuthenticator 使用的最小会话接口。
 *
 * 条件写入保证迟到的刷新结果不会覆盖登出或更新后的会话。
 */
interface AuthSessionStore {
    val sessionTokens: SessionTokens

    suspend fun rotateTokens(
        expectedRefreshToken: String,
        accessToken: String,
        refreshToken: String,
    ): Boolean

    suspend fun clearSessionIfMatches(
        accessToken: String? = null,
        refreshToken: String? = null,
    ): Boolean
}
