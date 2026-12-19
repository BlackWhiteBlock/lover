package com.lover.app.core.data

import android.content.Context
import android.util.Log
import androidx.datastore.preferences.core.edit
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
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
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
    private val tokenKey = stringPreferencesKey("session_tokens_v1")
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
                var loadedState = false
                var lastError: Throwable? = null
                repeat(6) { attempt ->
                    try {
                        if (loadPersistedSession()) {
                            loadedState = true
                            return@launch
                        }
                    } catch (error: Throwable) {
                        lastError = error
                    }
                    if (attempt < 5) kotlinx.coroutines.delay(200L * (attempt + 1))
                }
                if (!loadedState) {
                    Log.w(LOG_TAG, "会话读取失败，保留本地记录 ${lastError?.javaClass?.simpleName ?: "decrypt"}")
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

    private suspend fun loadPersistedSession(): Boolean {
        // 读取失败交给初始化的有限重试，不能把暂时不可读当作没有登录记录。
        val disk = context.sessionDataStore.data.first()
        val persisted = disk[stateKey]
        val tokenRecord = disk[tokenKey]?.let(::decodeTokenRecord)
        if (persisted == null && tokenRecord == null) {
            Log.w(LOG_TAG, "本地没有会话记录，显示登录页")
            _state.value = AppState(sessionLoaded = true)
            return true
        }
        val decoded = persisted?.let(::decodePersistedState)?.withoutEphemeralSignedUrls()
        if (decoded == null && tokenRecord == null) return false
        val ready = (decoded ?: AppState()).copy(
            accessToken = tokenRecord?.accessToken ?: decoded?.accessToken,
            refreshToken = tokenRecord?.refreshToken ?: decoded?.refreshToken,
            sessionLoaded = true,
        )
        currentAccessToken = ready.accessToken
        currentRefreshToken = ready.refreshToken
        _state.value = ready
        Log.w(
            LOG_TAG,
            if (ready.accessToken != null) "会话已从本地恢复" else "本地记录里没有访问令牌，显示登录页",
        )
        // 兼容旧版本的明文状态；读到后立即改写为 Keystore 加密格式。
        if (persisted != null && !persisted.startsWith(ENCRYPTED_PREFIX)) {
            try {
                persist(ready)
            } catch (error: Throwable) {
                // 加密失败时宁可要求重新登录，也不能继续保留明文敏感状态。
                Log.w(LOG_TAG, "明文会话改加密失败，已清除 ${error.javaClass.simpleName}")
                currentAccessToken = null
                currentRefreshToken = null
                _state.value = AppState(sessionLoaded = true)
                context.sessionDataStore.edit {
                    it.remove(stateKey)
                    it.remove(tokenKey)
                }
            }
        }
        return true
    }

    val snapshot: AppState
        get() = _state.value.copy(
            accessToken = currentAccessToken,
            refreshToken = currentRefreshToken,
        )

    override val sessionTokens: SessionTokens
        get() = SessionTokens(currentAccessToken, currentRefreshToken)

    suspend fun update(expectedEpoch: Long = _state.value.sessionEpoch, transform: (AppState) -> AppState) {
        loaded.await()
        mutex.withLock {
            if (_state.value.sessionEpoch != expectedEpoch) return
            withContext(Dispatchers.IO) {
                val before = snapshot
                val next = transform(before).copy(loading = false, sessionLoaded = true)
                if (next != before) {
                    persist(next)
                    _state.value = next
                }
            }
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
            withContext(Dispatchers.IO) {
                val next = AppState(
                    accessToken = accessToken,
                    refreshToken = refreshToken,
                    sessionLoaded = true,
                    sessionEpoch = _state.value.sessionEpoch + 1,
                )
                // 新账号正文和令牌必须在同一笔磁盘事务中切换。
                val tokens = cipher.encrypt(json.encodeToString(SessionTokens(accessToken, refreshToken)))
                val body = cipher.encrypt(json.encodeToString(next))
                context.sessionDataStore.edit {
                    it[tokenKey] = tokens
                    it[stateKey] = body
                }
                currentAccessToken = accessToken
                currentRefreshToken = refreshToken
                _state.value = next
            }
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
            // 先单独写下令牌。正文很大，写入失败或进程被杀掉时，不能把服务器已换发的刷新令牌弄丢。
            persistTokenRecord(accessToken, refreshToken)
            currentAccessToken = accessToken
            currentRefreshToken = refreshToken
            val next = snapshot.copy(loading = false, sessionLoaded = true)
            try {
                persist(next)
            } catch (error: Throwable) {
                Log.w(LOG_TAG, "会话正文写入失败，令牌已单独保存 ${error.javaClass.simpleName}")
            }
            _state.value = next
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

    suspend fun clearSession(expectedEpoch: Long = _state.value.sessionEpoch) {
        loaded.await()
        mutex.withLock {
            if (_state.value.sessionEpoch == expectedEpoch) clearSessionLocked()
        }
    }

    private suspend fun clearSessionLocked() {
        // 先确认磁盘状态已删除，再发布内存登出，避免“看似登出、重启又恢复”。
        context.sessionDataStore.edit {
            it.remove(stateKey)
            it.remove(tokenKey)
        }
        currentAccessToken = null
        currentRefreshToken = null
        val cleared = AppState(sessionLoaded = true, sessionEpoch = _state.value.sessionEpoch + 1)
        _state.value = cleared
        Log.w(LOG_TAG, "会话已清除", Throwable("clearSession"))
    }

    private suspend fun persistTokenRecord(accessToken: String, refreshToken: String) {
        val encrypted = cipher.encrypt(json.encodeToString(SessionTokens(accessToken, refreshToken)))
        context.sessionDataStore.edit { preferences ->
            preferences[tokenKey] = encrypted
        }
    }

    private fun decodeTokenRecord(value: String): SessionTokens? {
        val serialized = cipher.decrypt(value) ?: return null
        return runCatching { json.decodeFromString<SessionTokens>(serialized) }.getOrNull()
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
