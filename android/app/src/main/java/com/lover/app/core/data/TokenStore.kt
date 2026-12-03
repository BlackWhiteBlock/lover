package com.lover.app.core.data

import android.content.Context
import android.util.Log
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.lover.app.core.model.AppState
import dagger.hilt.android.qualifiers.ApplicationContext
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

private val Context.sessionDataStore by preferencesDataStore("lover_session")

@Singleton
class TokenStore @Inject constructor(
    @ApplicationContext private val context: Context,
    private val json: Json,
    private val cipher: SessionStateCipher,
) : AuthSessionStore {
    private val stateKey = stringPreferencesKey("app_state_v2")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mutex = Mutex()
    private val loaded = CompletableDeferred<Unit>()
    @Volatile private var currentAccessToken: String? = null
    @Volatile private var currentRefreshToken: String? = null

    private val _state = MutableStateFlow(AppState())
    val state: StateFlow<AppState> = _state.asStateFlow()

    init {
        scope.launch {
            try {
                val disk = context.sessionDataStore.data
                    .catch { emit(emptyPreferences()) }
                    .first()
                val persisted = disk[stateKey]
                val decoded = persisted
                    ?.let(::decodePersistedState)
                    ?.withoutEphemeralSignedUrls()
                val ready = (decoded ?: AppState()).copy(sessionLoaded = true)
                currentAccessToken = ready.accessToken
                currentRefreshToken = ready.refreshToken
                _state.value = ready
                // 兼容旧版本的明文状态；读到后立即改写为 Keystore 加密格式。
                if (persisted != null && !persisted.startsWith(ENCRYPTED_PREFIX)) {
                    try {
                        persist(ready)
                    } catch (error: Throwable) {
                        // 加密失败时宁可要求重新登录，也不能继续保留明文敏感状态。
                        currentAccessToken = null
                        currentRefreshToken = null
                        _state.value = AppState(sessionLoaded = true)
                        context.sessionDataStore.edit { it.remove(stateKey) }
                    }
                } else if (persisted != null && decoded == null) {
                    // 切到后台后进程被杀掉时，密钥库可能暂时读不出。删掉记录会表现为重新登录。
                    Log.w(LOG_TAG, "会话暂时无法解密，保留本地记录")
                    currentAccessToken = null
                    currentRefreshToken = null
                    _state.value = AppState(sessionLoaded = true)
                }
            } finally {
                if (!_state.value.sessionLoaded) {
                    _state.value = AppState(sessionLoaded = true)
                }
                loaded.complete(Unit)
            }
        }
    }

    val snapshot: AppState
        get() = _state.value.copy(
            accessToken = currentAccessToken,
            refreshToken = currentRefreshToken,
        )

    override val sessionTokens: SessionTokens
        get() = SessionTokens(currentAccessToken, currentRefreshToken)

    suspend fun update(transform: (AppState) -> AppState) {
        loaded.await()
        mutex.withLock {
            val next = transform(snapshot).copy(loading = false, sessionLoaded = true)
            persistAndPublish(next)
        }
    }

    private fun AppState.withoutEphemeralSignedUrls(): AppState = copy(
        media = media.map { item ->
            item.copy(
                assets = item.assets.map { part ->
                    part.copy(url = "", thumbnailUrl = null)
                },
            )
        },
    )

    suspend fun saveTokens(accessToken: String, refreshToken: String) {
        loaded.await()
        mutex.withLock {
            persistAndPublish(
                snapshot.copy(
                    accessToken = accessToken,
                    refreshToken = refreshToken,
                    sessionReady = false,
                    loading = false,
                    sessionLoaded = true,
                ),
            )
        }
    }

    override suspend fun rotateTokens(
        expectedRefreshToken: String,
        accessToken: String,
        refreshToken: String,
    ): Boolean {
        loaded.await()
        return mutex.withLock {
            if (currentRefreshToken != expectedRefreshToken) return@withLock false
            persistAndPublish(
                snapshot.copy(
                    accessToken = accessToken,
                    refreshToken = refreshToken,
                    loading = false,
                    sessionLoaded = true,
                ),
            )
            true
        }
    }

    override suspend fun clearSessionIfMatches(
        accessToken: String?,
        refreshToken: String?,
    ): Boolean {
        loaded.await()
        return mutex.withLock {
            val accessMatches = accessToken == null || currentAccessToken == accessToken
            val refreshMatches = refreshToken == null || currentRefreshToken == refreshToken
            if (!accessMatches || !refreshMatches) return@withLock false
            clearSessionLocked()
            true
        }
    }

    suspend fun clearSession() {
        loaded.await()
        mutex.withLock { clearSessionLocked() }
    }

    private suspend fun clearSessionLocked() {
        // 先确认磁盘状态已删除，再发布内存登出，避免“看似登出、重启又恢复”。
        context.sessionDataStore.edit { it.remove(stateKey) }
        currentAccessToken = null
        currentRefreshToken = null
        val cleared = AppState(sessionLoaded = true)
        _state.value = cleared
    }

    private suspend fun persistAndPublish(next: AppState) {
        persist(next)
        currentAccessToken = next.accessToken
        currentRefreshToken = next.refreshToken
        _state.value = next
    }

    private suspend fun persist(state: AppState) {
        val serialized = json.encodeToString(state.withoutEphemeralSignedUrls())
        val encrypted = cipher.encrypt(serialized)
        context.sessionDataStore.edit { preferences ->
            preferences[stateKey] = encrypted
        }
    }

    private fun decodePersistedState(value: String): AppState? {
        val serialized = if (value.startsWith(ENCRYPTED_PREFIX)) {
            cipher.decrypt(value)
        } else {
            value
        } ?: return null
        return runCatching { json.decodeFromString<AppState>(serialized) }.getOrNull()
    }

    companion object {
        private const val ENCRYPTED_PREFIX = "enc_v1:"
        private const val LOG_TAG = "LoverSession"
    }
}
