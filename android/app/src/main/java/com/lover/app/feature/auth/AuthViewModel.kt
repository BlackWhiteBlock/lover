package com.lover.app.feature.auth

import android.app.Activity
import android.content.Context
import android.util.Log
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.lover.app.core.auth.PnvsLoginHelper
import com.lover.app.core.data.AppRepository
import com.lover.app.core.notice.NoticeStore
import com.lover.app.core.privacy.PrivacyConsentStore
import dagger.hilt.android.qualifiers.ApplicationContext
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.job

enum class AuthAction { PNVS, SMS_LOGIN, SEND_CODE }

@HiltViewModel
class AuthViewModel @Inject constructor(
    @ApplicationContext private val appContext: Context,
    private val repository: AppRepository,
    private val noticeStore: NoticeStore,
    private val pnvsLoginHelper: PnvsLoginHelper,
) : ViewModel() {
    private val _message = MutableStateFlow<String?>(null)
    val message = _message.asStateFlow()

    private val _cooldownSeconds = MutableStateFlow(0)
    val cooldownSeconds = _cooldownSeconds.asStateFlow()

    private val _pnvsReady = MutableStateFlow(false)
    val pnvsReady = _pnvsReady.asStateFlow()

    private val _showSmsFallback = MutableStateFlow(false)
    val showSmsFallback = _showSmsFallback.asStateFlow()

    private val _activeAction = MutableStateFlow<AuthAction?>(null)
    val activeAction = _activeAction.asStateFlow()

    private val _pnvsHint = MutableStateFlow<String?>(null)
    val pnvsHint = _pnvsHint.asStateFlow()

    private var countdownJob: Job? = null
    private var authorizationJob: Job? = null

    init {
        preparePnvs()
    }

    private fun preparePnvs() {
        viewModelScope.launch {
            if (!PrivacyConsentStore.accepted(appContext)) {
                markPnvsUnavailable("请先同意隐私政策")
                return@launch
            }
            if (!pnvsLoginHelper.isSdkAvailable()) {
                markPnvsUnavailable("本机号登录需先放入阿里云号码认证 SDK（见 app/libs/README）")
                return@launch
            }
            try {
                val info = repository.fetchPnvsSdkInfo()
                if (!info.enabled || info.secretInfo.isBlank()) {
                    markPnvsUnavailable("服务端未开启本机号登录，请检查 PNVS 配置")
                    return@launch
                }
                val ready = pnvsLoginHelper.prepare(
                    secretInfo = info.secretInfo,
                    privacyUrl = info.privacyUrl,
                    termsUrl = info.termsUrl,
                    onLog = { Log.i(TAG, it) },
                )
                if (ready) {
                    _pnvsReady.value = true
                    _pnvsHint.value = null
                } else {
                    markPnvsUnavailable("本机号登录暂不可用，请使用验证码")
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                markPnvsUnavailable("本机号登录暂不可用，请使用验证码")
            }
        }
    }

    private fun markPnvsUnavailable(hint: String) {
        _pnvsReady.value = false
        _pnvsHint.value = hint
        _showSmsFallback.value = true
    }

    fun showSmsFallback() {
        _showSmsFallback.value = true
    }

    fun oneClickLogin(activity: Activity) {
        if (!_pnvsReady.value) return
        runAction(AuthAction.PNVS) {
            authorizationJob = currentCoroutineContext().job
            val token = try {
                pnvsLoginHelper.getLoginToken(activity, onLog = { Log.i(TAG, it) })
            } finally {
                authorizationJob = null
            }
            repository.loginWithPnvsToken(token)
        }
    }

    fun cancelAuthorization() {
        authorizationJob?.cancel()
    }

    fun sendCode(phone: String) {
        if (_cooldownSeconds.value > 0) return
        runAction(AuthAction.SEND_CODE) {
            val response = repository.sendSms(phone.trim())
            noticeStore.info("验证码已发送")
            startCooldown(response.cooldownSeconds.takeIf { it > 0 } ?: 60)
        }
    }

    private fun startCooldown(seconds: Int) {
        countdownJob?.cancel()
        countdownJob = viewModelScope.launch {
            for (left in seconds downTo 1) {
                _cooldownSeconds.value = left
                delay(1_000)
            }
            _cooldownSeconds.value = 0
        }
    }

    fun login(phone: String, code: String) {
        runAction(AuthAction.SMS_LOGIN) { repository.login(phone.trim(), code.trim()) }
    }

    private fun runAction(action: AuthAction, block: suspend () -> Unit) {
        viewModelScope.launch {
            if (!_activeAction.compareAndSet(null, action)) return@launch
            try {
                _message.value = null
                if (action != AuthAction.SEND_CODE) noticeStore.clear()
                block()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                if (action == AuthAction.PNVS) {
                    _showSmsFallback.value = true
                    if (error.message?.contains("取消") == true) return@launch
                }
                _message.value = error.message?.takeIf { it.isNotBlank() } ?: "操作失败，请稍后重试"
            } finally {
                _activeAction.value = null
            }
        }
    }

    companion object {
        private const val TAG = "AuthPnvs"
    }
}
