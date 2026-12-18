package com.lover.app.feature.main

import android.content.Context
import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.lover.app.core.data.AppRepository
import com.lover.app.core.media.ContentMediaResolver
import com.lover.app.core.media.MediaDraftStore
import com.lover.app.core.model.*
import com.lover.app.core.network.isUnauthorized
import com.lover.app.core.notice.NoticeStore
import com.lover.app.core.push.LoverPush
import com.lover.app.core.push.PushAlerts
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import java.time.LocalDate
import java.util.UUID
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

enum class MainTab { HOME, TIMELINE, ANNIVERSARY, LETTERS, PROFILE }

enum class LetterHistoryFilter(val apiValue: String, val label: String) {
    ALL("all", "全部"),
    RECEIVED("received", "收到"),
    SENT("sent", "寄出"),
    CAPSULE("capsule", "时间胶囊"),
}

/** 时光页展示中的本地上传任务（未入库前） */
data class PendingMediaUpload(
    val id: String,
    val caption: String,
    val mediaDate: String,
    val previewUri: Uri,
    val uris: List<Uri>,
    val assetCount: Int,
    val completed: Int = 0,
    val total: Int,
    val fileFraction: Float = 0f,
    val phase: String = "正在存下",
    val failed: Boolean = false,
    val errorText: String? = null,
) {
    val progress: Float
        get() {
            if (total <= 0) return 0f
            val overall = (completed + fileFraction.coerceIn(0f, 1f)) / total
            return overall.coerceIn(0f, 1f)
        }
}

@HiltViewModel
class MainViewModel @Inject constructor(
    @ApplicationContext private val appContext: Context,
    private val repository: AppRepository,
    private val noticeStore: NoticeStore,
    private val mediaDraftStore: MediaDraftStore,
    private val mediaResolver: ContentMediaResolver,
) : ViewModel() {
    val data = repository.state
    private val _selectedTab = MutableStateFlow(MainTab.HOME)
    val selectedTab = _selectedTab.asStateFlow()
    private val _restoreComplete = MutableStateFlow(false)
    val restoreComplete = _restoreComplete.asStateFlow()
    private val _promptTogetherDate = MutableStateFlow(false)
    val promptTogetherDate = _promptTogetherDate.asStateFlow()
    private val _pendingMediaUploads = MutableStateFlow<List<PendingMediaUpload>>(emptyList())
    val pendingMediaUploads = _pendingMediaUploads.asStateFlow()
    private val uploadJobs = mutableMapOf<String, Job>()
    private val _letterHistoryFilter = MutableStateFlow(LetterHistoryFilter.ALL)
    val letterHistoryFilter = _letterHistoryFilter.asStateFlow()
    private val _coupleRevealEvent = MutableSharedFlow<String>(extraBufferCapacity = 1)
    val coupleRevealEvent = _coupleRevealEvent.asSharedFlow()

    private var bindPollJob: Job? = null

    init {
        PushAlerts.onAlert = { _ ->
            // 应用内横幅已移除：对方动态只保留极光系统推送，这里仅静默同步邀约状态
            viewModelScope.launch { runCatching { repository.refreshOutingState() } }
        }
        // 登出后 Tab 立刻回到 HOME，避免再次登录时先闪「我们」再切「空间」
        viewModelScope.launch {
            repository.state.collect { state ->
                if (state.accessToken == null) {
                    _selectedTab.value = MainTab.HOME
                    _letterHistoryFilter.value = LetterHistoryFilter.ALL
                }
            }
        }
        // 登录写进内存时页面通常已经在前台，不会再走一次 ON_RESUME。
        viewModelScope.launch {
            repository.state
                .map { it.accessToken != null }
                .distinctUntilChanged()
                .collect { loggedIn ->
                    if (loggedIn) registerPushIfLoggedIn()
                }
        }
        viewModelScope.launch {
            val loaded = repository.state.first { it.sessionLoaded }
            if (loaded.accessToken != null) {
                runCatching { repository.restoreSession() }
                    .onFailure { error ->
                        if (error.isUnauthorized() || repository.state.value.accessToken == null) {
                            noticeStore.clearAll()
                        } else {
                            noticeStore.error(error.message ?: "刷新失败，已显示缓存")
                        }
                    }
                refreshMediaUnreadBadge()
                refreshLetterUnreadBadge()
            }
            _restoreComplete.value = true
        }
        // linked: false → true 时触发恋爱主题转场；冷启动已绑定则静默记为已播过
        viewModelScope.launch {
            var previousLinked: Boolean? = null
            repository.state.collect { state ->
                if (state.accessToken == null) {
                    previousLinked = null
                    return@collect
                }
                val linkId = state.coupleLinkId
                    ?: state.couple?.coupleLinkId?.takeIf { it.isNotBlank() }
                val prev = previousLinked
                previousLinked = state.linked
                when {
                    prev == null && state.linked && !linkId.isNullOrBlank() &&
                        state.coupleThemeRevealShownLinkId != linkId -> {
                        repository.markCoupleThemeRevealShown(linkId)
                    }
                    prev == false && state.linked && !linkId.isNullOrBlank() &&
                        state.coupleThemeRevealShownLinkId != linkId -> {
                        _coupleRevealEvent.tryEmit(linkId)
                    }
                }
            }
        }
        // 发起人：有未完成的出站绑定时轮询，以便对方确认后立刻进入恋爱转场
        viewModelScope.launch {
            repository.state
                .map { it.pendingOutgoingBind?.id to it.linked }
                .distinctUntilChanged()
                .collect { (outgoingId, linked) ->
                    bindPollJob?.cancel()
                    if (outgoingId != null && !linked) {
                        bindPollJob = viewModelScope.launch {
                            while (isActive) {
                                delay(4_000)
                                runCatching { repository.refreshAll() }
                            }
                        }
                    }
                }
        }
    }

    suspend fun legalLinks() = repository.legalLinks()

    suspend fun submitFeedback(name: String, contact: String, message: String) {
        repository.submitFeedback(name, contact, message)
    }

    fun refreshSessionQuietly() = viewModelScope.launch {
        if (repository.state.value.accessToken == null) return@launch
        runCatching { repository.refreshAll() }
        refreshMediaUnreadBadge()
        refreshLetterUnreadBadge()
        registerPushIfLoggedIn()
        surfacePartnerNotices()
    }

    private var pushRegisterJob: Job? = null

    private fun registerPushIfLoggedIn() {
        if (repository.state.value.accessToken == null) return
        if (pushRegisterJob?.isActive == true) return
        pushRegisterJob = viewModelScope.launch {
            runCatching {
                val registrationId = LoverPush.registrationId(appContext)
                repository.registerPushDevice(registrationId)
            }.onFailure { error ->
                android.util.Log.i("LoverPush", "登记请求失败 ${error.message}")
            }
        }
    }

    private suspend fun surfacePartnerNotices() {
        val items = repository.fetchUnreadPartnerActivity()
            .filter { it.type.startsWith("outing_") && it.title.isNotBlank() }
        if (items.isEmpty()) return
        repository.markPartnerActivityRead(items.map { it.id })
        runCatching { repository.refreshOutingState() }
    }

    private val _outingBusy = MutableStateFlow(false)
    val outingBusy = _outingBusy.asStateFlow()

    /** 首页邀约卡快速回应，与 OutingViewModel 同源 Repository，状态经 currentOuting 自动同步。 */
    fun acceptOuting(id: String) = respondOuting("要约成功") { repository.acceptOuting(id) }

    fun declineOuting(id: String) = respondOuting("已告诉对方，这次先不去") { repository.declineOuting(id) }

    fun cancelOuting(id: String) = respondOuting("已取消邀请") { repository.cancelOuting(id) }

    private fun respondOuting(success: String, block: suspend () -> Unit) {
        if (_outingBusy.value) return
        viewModelScope.launch {
            _outingBusy.value = true
            try {
                block()
                noticeStore.success(success)
            } catch (error: Throwable) {
                noticeStore.error(error.message ?: "操作失败")
            } finally {
                _outingBusy.value = false
            }
        }
    }

    val mediaUnreadCount = repository.mediaUnreadCount
    val letterUnreadCount = repository.letterUnreadCount
    val mediaHasMore = repository.mediaHasMore
    val mediaYears = repository.mediaYears
    val mediaYearFilter = repository.mediaYearFilterState

    private suspend fun refreshMediaUnreadBadge() {
        runCatching { repository.refreshMediaUnreadSummary() }
    }

    private suspend fun refreshLetterUnreadBadge() {
        runCatching { repository.refreshLetterUnreadSummary() }
    }

    suspend fun openLetter(id: String): Letter? =
        runCatching { repository.openLetter(id) }.getOrNull()

    suspend fun fetchLetterDetail(id: String): Letter? =
        runCatching { repository.fetchLetterDetail(id) }.getOrNull()

    fun setMediaYearFilter(year: Int?) = viewModelScope.launch {
        runCatching { repository.setMediaYearFilter(year) }
            .onFailure { error ->
                if (!error.isUnauthorized()) {
                    noticeStore.error(error.message ?: "筛选失败")
                }
            }
    }

    fun refreshMediaYears() = viewModelScope.launch {
        runCatching { repository.refreshMediaYears() }
    }

    fun setLetterHistoryFilter(filter: LetterHistoryFilter) = viewModelScope.launch {
        if (_letterHistoryFilter.value == filter) return@launch
        runCatching { repository.refreshLetters(filter.apiValue) }
            .onSuccess { _letterHistoryFilter.value = filter }
            .onFailure { error ->
                if (!error.isUnauthorized()) {
                    noticeStore.error(error.message ?: "筛选失败")
                }
            }
    }

    suspend fun loadUnreadMediaPage(cursor: String?): MediaUnreadPage? =
        runCatching { repository.fetchUnreadMedia(cursor) }.getOrNull()

    fun markAllUnreadMediaRead() = viewModelScope.launch {
        runCatching { repository.markAllUnreadMediaRead() }
    }

    fun markCoupleThemeRevealShown(linkId: String) = viewModelScope.launch {
        repository.markCoupleThemeRevealShown(linkId)
    }

    fun selectTab(tab: MainTab) {
        _selectedTab.value = tab
        if (tab == MainTab.TIMELINE) {
            refreshMediaYears()
            viewModelScope.launch { refreshMediaUnreadBadge() }
        }
        if (tab == MainTab.LETTERS) {
            viewModelScope.launch { refreshLetterUnreadBadge() }
        }
    }

    fun openMediaDetail(item: MediaItem, onReady: (MediaItem) -> Unit) = viewModelScope.launch {
        // 打开即视为已读（对方发布/修改的时光）
        runCatching { repository.markMediaRead(item.id) }
        runCatching { repository.ensureMediaOriginals(item) }
            .onSuccess(onReady)
            .onFailure { error ->
                if (error.isUnauthorized() || repository.state.value.accessToken == null) {
                    noticeStore.clear()
                } else {
                    // 原图签发失败时仍打开详情（可用缩略图预览）
                    noticeStore.error(error.message ?: "原图加载失败")
                    onReady(item)
                }
            }
    }

    /** 邀约记录卡入口：按 id 加载时光后复用详情打开链路 */
    fun openMediaDetailById(id: String, onReady: (MediaItem) -> Unit) = viewModelScope.launch {
        runCatching { repository.loadMedia(id) }
            .onSuccess { item -> openMediaDetail(item, onReady) }
            .onFailure { error ->
                if (error.isUnauthorized() || repository.state.value.accessToken == null) {
                    noticeStore.clear()
                } else {
                    noticeStore.error(error.message ?: "时光加载失败")
                }
            }
    }

    fun requestBind(phone: String) = launchAction("已发送绑定请求") {
        require(phone.trim().length == 11) { "请输入对方手机号" }
        repository.requestBind(phone)
    }

    fun acceptBind(id: String) = launchAction("绑定成功") {
        val result = repository.acceptBind(id)
        if (result.needsTogetherDate) {
            _promptTogetherDate.value = true
        }
    }

    fun rejectBind(id: String) = launchAction("已拒绝") {
        repository.rejectBind(id)
    }

    fun cancelBind(id: String) = launchAction("已取消") {
        repository.cancelBind(id)
    }

    fun dismissTogetherDatePrompt() {
        _promptTogetherDate.value = false
    }

    fun saveTogetherDate(date: String?) = launchAction(if (date == null) null else "已保存") {
        if (date != null) LocalDate.parse(date)
        repository.updateTogetherDate(date)
        _promptTogetherDate.value = false
    }

    fun updateCoupleCard(
        name: String,
        togetherDate: String?,
        coverUri: Uri?,
        clearCover: Boolean,
    ) = launchAction("已保存") {
        require(name.isNotBlank()) { "请填写空间名称" }
        if (togetherDate != null) LocalDate.parse(togetherDate)
        repository.updateCoupleCard(
            name = name.trim(),
            togetherDate = togetherDate,
            coverUri = coverUri,
            clearCover = clearCover,
        )
    }

    fun updatePersonalCard(spaceName: String, avatarUri: Uri?) = launchAction("已保存") {
        require(spaceName.isNotBlank()) { "请填写空间名称" }
        repository.updatePersonalCard(spaceName.trim(), avatarUri)
    }

    fun updateAvatar(avatarUri: Uri) = launchAction("头像已更新") {
        repository.updateAvatar(avatarUri)
    }

    suspend fun lookupUser(phone: String): UserLookupResponse =
        repository.lookupUser(phone)

    private fun requireSpace() {
        require(repository.state.value.profileCompleted && repository.state.value.personalSpaceId != null) {
            "请先完成空间创建"
        }
    }

    fun timelineDraftUserId(): String =
        repository.state.value.user?.id?.takeIf { it.isNotBlank() } ?: "local"

    fun timelineDraftStore(): MediaDraftStore = mediaDraftStore

    fun mediaRejection(uri: Uri): String? =
        runCatching { mediaResolver.resolve(uri) }.exceptionOrNull()?.message

    fun reportIssue(message: String) {
        noticeStore.error(message)
    }

    /** 大小检查通过后调用。立刻入队并返回，上传在时光页顶部继续。 */
    fun enqueueTimeline(uris: List<Uri>, caption: String, date: String) {
        if (!repository.state.value.profileCompleted || repository.state.value.personalSpaceId == null) {
            error("请先完成空间创建")
        }
        if (uris.isEmpty()) error("请选择至少一张照片或视频")
        runCatching { LocalDate.parse(date) }.getOrElse { error("日期无效") }
        val userId = timelineDraftUserId()
        val jobId = UUID.randomUUID().toString()
        val adopted = mediaDraftStore.save(userId, caption, date, uris)
            ?.let { mediaDraftStore.adopt(userId, jobId) }
            ?: error("无法开始上传")
        val pending = PendingMediaUpload(
            id = jobId,
            caption = adopted.caption,
            mediaDate = adopted.date.ifBlank { date },
            previewUri = adopted.uris.first(),
            uris = adopted.uris,
            assetCount = adopted.uris.size,
            total = adopted.uris.size,
        )
        _pendingMediaUploads.value = listOf(pending) + _pendingMediaUploads.value
        startTimelineUpload(jobId)
    }

    fun retryTimelineUpload(jobId: String) {
        val current = _pendingMediaUploads.value.firstOrNull { it.id == jobId && it.failed } ?: return
        _pendingMediaUploads.value = _pendingMediaUploads.value.map { item ->
            if (item.id != jobId) item else item.copy(
                failed = false,
                errorText = null,
                phase = "正在存下",
                completed = 0,
                fileFraction = 0f,
            )
        }
        startTimelineUpload(current.id)
    }

    fun abandonTimelineUpload(jobId: String) {
        uploadJobs.remove(jobId)?.cancel()
        mediaDraftStore.release(timelineDraftUserId(), jobId)
        _pendingMediaUploads.value = _pendingMediaUploads.value.filter { it.id != jobId }
    }

    private fun startTimelineUpload(jobId: String) {
        if (uploadJobs[jobId]?.isActive == true) return
        val snapshot = _pendingMediaUploads.value.firstOrNull { it.id == jobId } ?: return
        uploadJobs[jobId] = viewModelScope.launch {
            try {
                repository.addMediaBatch(snapshot.uris, snapshot.caption, snapshot.mediaDate) { progress ->
                    _pendingMediaUploads.value = _pendingMediaUploads.value.map { item ->
                        if (item.id != jobId) item else item.copy(
                            completed = progress.completedFiles,
                            total = progress.totalFiles.coerceAtLeast(1),
                            fileFraction = progress.fileFraction,
                            phase = "正在存下",
                            failed = false,
                            errorText = null,
                        )
                    }
                }
                mediaDraftStore.release(timelineDraftUserId(), jobId)
                _pendingMediaUploads.value = _pendingMediaUploads.value.filter { it.id != jobId }
                noticeStore.success("已保存")
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Throwable) {
                if (error.isUnauthorized() || repository.state.value.accessToken == null) {
                    noticeStore.clear()
                }
                val message = error.message ?: "上传失败"
                val stillThere = _pendingMediaUploads.value.any { it.id == jobId }
                if (stillThere) {
                    _pendingMediaUploads.value = _pendingMediaUploads.value.map { item ->
                        if (item.id != jobId) item else item.copy(
                            failed = true,
                            phase = "没有存下",
                            errorText = message,
                        )
                    }
                    noticeStore.error(message)
                }
            }
        }
    }

    fun updateMedia(
        id: String,
        caption: String,
        date: String? = null,
        assetOrder: List<AppRepository.MediaEditOrderItem>? = null,
    ) = launchAction("已保存") {
        requireSpace()
        date?.let { LocalDate.parse(it) }
        repository.updateMedia(id, caption, date, assetOrder)
    }

    fun deleteMedia(id: String) = launchAction("已删除") {
        requireSpace()
        repository.deleteMedia(id)
    }

    fun loadMoreMedia() = viewModelScope.launch {
        runCatching { repository.loadMoreMedia() }
    }

    fun addAnniversary(title: String, date: String, type: AnniversaryType) = launchAction("已保存") {
        requireSpace()
        require(title.isNotBlank()) { "请填写纪念日名称" }
        LocalDate.parse(date)
        repository.addAnniversary(title, date, type)
    }

    fun updateAnniversary(id: String, title: String, date: String, type: AnniversaryType) = launchAction("已保存") {
        requireSpace()
        require(title.isNotBlank()) { "请填写纪念日名称" }
        LocalDate.parse(date)
        repository.updateAnniversary(id, title, date, type)
    }

    fun deleteAnniversary(id: String) = launchAction("已删除") {
        requireSpace()
        repository.deleteAnniversary(id)
    }

    fun addLetter(
        title: String,
        content: String,
        type: LetterType,
        unlockDate: String?,
        unlockOnPartnerBind: Boolean = false,
    ) = launchAction("已保存") {
        requireSpace()
        validateLetter(
            title,
            content,
            type,
            unlockDate,
            unlockOnPartnerBind,
            linked = repository.state.value.linked,
        )
        repository.addLetter(title, content, type, unlockDate, unlockOnPartnerBind)
    }

    fun deleteLetter(id: String) = launchAction("已删除") {
        requireSpace()
        repository.deleteLetter(id)
    }

    suspend fun signAssetUrl(assetId: String): String =
        repository.signAssetOriginalUrl(assetId)

    fun refresh() = viewModelScope.launch {
        runCatching { repository.restoreSession() }
            .onFailure { error ->
                if (error.isUnauthorized() || repository.state.value.accessToken == null) {
                    noticeStore.clear()
                } else {
                    noticeStore.error(error.message ?: "刷新失败")
                }
            }
    }

    fun sendCurrentPhoneCode(onSent: (Int) -> Unit) = viewModelScope.launch {
        runCatching { repository.sendCurrentPhoneCode() }
            .onSuccess { response ->
                noticeStore.info("验证码已发送")
                onSent(response.cooldownSeconds.takeIf { it > 0 } ?: 60)
            }
            .onFailure { error ->
                noticeStore.error(error.message ?: "发送失败")
            }
    }

    fun verifyCurrentPhone(code: String, onVerified: (String) -> Unit) = viewModelScope.launch {
        runCatching { repository.verifyCurrentPhone(code) }
            .onSuccess(onVerified)
            .onFailure { error ->
                noticeStore.error(error.message ?: "验证失败")
            }
    }

    fun sendPhoneCode(phone: String, proof: String, onSent: (Int) -> Unit, onProofExpired: () -> Unit) = viewModelScope.launch {
        runCatching { repository.sendPhoneCode(phone, proof) }
            .onSuccess { response ->
                noticeStore.info("验证码已发送")
                onSent(response.cooldownSeconds.takeIf { it > 0 } ?: 60)
            }
            .onFailure { error ->
                if (error.message?.contains("请先验证当前手机号") == true) onProofExpired()
                noticeStore.error(error.message ?: "发送失败")
            }
    }

    fun changePhone(phone: String, code: String, proof: String, onDone: () -> Unit, onProofExpired: () -> Unit) = viewModelScope.launch {
        runCatching { repository.changePhone(phone, code, proof) }
            .onSuccess {
                noticeStore.success("手机号已更换")
                onDone()
            }
            .onFailure { error ->
                if (error.message?.contains("请先验证当前手机号") == true) onProofExpired()
                noticeStore.error(error.message ?: "更换失败")
            }
    }

    fun deleteAccount() = viewModelScope.launch {
        noticeStore.clear()
        runCatching { repository.unregisterPushDevice(LoverPush.savedId(appContext)) }
        runCatching { repository.deleteAccount() }
            .onFailure { error ->
                noticeStore.error(error.message ?: "注销失败")
            }
    }

    fun logout() = viewModelScope.launch {
        noticeStore.clear()
        runCatching { repository.unregisterPushDevice(LoverPush.savedId(appContext)) }
        runCatching { repository.logout() }
            .onFailure { error ->
                if (!error.isUnauthorized() && repository.state.value.accessToken != null) {
                    noticeStore.error(error.message ?: "退出失败")
                }
            }
    }

    fun requestUnbinding(reason: String?) = launchAction("已提交") {
        repository.requestUnbinding(reason)
    }

    fun confirmUnbinding(id: String) = launchAction(null) {
        repository.confirmUnbinding(id)
    }

    fun cancelUnbinding(id: String) = launchAction("已取消") {
        repository.cancelUnbinding(id)
    }

    private fun launchAction(
        successMessage: String?,
        block: suspend () -> Unit,
    ) = viewModelScope.launch {
        runCatching { block() }
            .onSuccess {
                if (!successMessage.isNullOrBlank()) {
                    noticeStore.success(successMessage)
                }
            }
            .onFailure { error ->
                if (error.isUnauthorized() || repository.state.value.accessToken == null) {
                    noticeStore.clear()
                } else {
                    noticeStore.error(error.message ?: "操作失败")
                }
            }
    }

    companion object {
        fun validateLetter(
            title: String,
            content: String,
            type: LetterType,
            unlockDate: String?,
            unlockOnPartnerBind: Boolean = false,
            linked: Boolean = true,
            today: LocalDate = LocalDate.now(),
        ) {
            require(title.isNotBlank()) { "请填写标题" }
            require(content.isNotBlank()) { "请写下想说的话" }
            if (type == LetterType.INSTANT) {
                require(linked) { "绑定另一半后才能发送即时信" }
            }
            if (type == LetterType.CAPSULE && !unlockOnPartnerBind) {
                require(!unlockDate.isNullOrBlank()) { "请选择解锁日期，或勾选绑定后开启" }
                require(LocalDate.parse(unlockDate).isAfter(today)) { "解锁日期必须晚于今天" }
            }
        }
    }
}
