package com.lover.app.feature.outing

import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.lover.app.core.data.AppRepository
import com.lover.app.core.media.mediaResult
import com.lover.app.core.model.MediaItem
import com.lover.app.core.model.OutingCompleteResult
import com.lover.app.core.model.OutingPlace
import com.lover.app.core.model.PendingOutingMemory
import com.lover.app.core.notice.NoticeStore
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch

@HiltViewModel
class OutingViewModel @Inject constructor(
    private val repository: AppRepository,
    private val noticeStore: NoticeStore,
) : ViewModel() {
    val data = repository.state

    private val _places = MutableStateFlow<List<OutingPlace>>(emptyList())
    val places = _places.asStateFlow()

    private val _cities = MutableStateFlow<List<String>>(emptyList())
    val cities = _cities.asStateFlow()

    private val _categories = MutableStateFlow<List<String>>(emptyList())
    val categories = _categories.asStateFlow()

    private val _visited = MutableStateFlow<Set<String>>(emptySet())
    val visited = _visited.asStateFlow()

    private val _favorites = MutableStateFlow<Set<String>>(emptySet())
    val favorites = _favorites.asStateFlow()

    private val _busy = MutableStateFlow(false)
    val busy = _busy.asStateFlow()

    /** 由页面的 LaunchedEffect 持有请求，离开或切换补记时取消。 */
    suspend fun loadMedia(id: String): MediaItem {
        require(id.isNotBlank()) { "缺少时光编号" }
        val epoch = data.value.sessionEpoch
        val item = repository.loadMedia(id)
        checkSession(epoch)
        check(item.id == id) { "时光详情与当前记录不匹配" }
        return item
    }

    private suspend fun checkSession(epoch: Long) {
        currentCoroutineContext().ensureActive()
        if (data.value.sessionEpoch != epoch) throw CancellationException("会话已切换")
    }

    fun load() {
        viewModelScope.launch {
            mediaResult { repository.refreshOutingState() }
            mediaResult { _categories.value = repository.outingPlaceCategories() }
            mediaResult { _cities.value = repository.outingCities() }
            mediaResult { _visited.value = repository.visitedOutingPlaces().toSet() }
            mediaResult { _favorites.value = repository.favoriteOutingPlaces().map { it.id }.toSet() }
            mediaResult { _places.value = repository.outingPlaces() }
                .onFailure { noticeStore.error(it.message ?: "地点加载失败") }
        }
    }

    suspend fun history() = repository.outingHistory()

    suspend fun favorites() = repository.favoriteOutingPlaces()

    fun info(text: String) = noticeStore.info(text)

    suspend fun describeHere(latitude: Double, longitude: Double) =
        repository.describeHere(latitude, longitude)

    fun invite(placeId: String, recordMemory: Boolean = true, meetAt: String, onDone: () -> Unit = {}) {
        act("已邀请，等 TA 回应") {
            repository.createOuting(placeId, recordMemory, meetAt)
            onDone()
        }
    }

    fun cancel(id: String) = act("已取消邀请") { repository.cancelOuting(id) }

    fun accept(id: String) = act("要约成功") { repository.acceptOuting(id) }

    fun decline(id: String) = act("已告诉对方，这次先不去") { repository.declineOuting(id) }

    fun abandon(id: String, onDone: () -> Unit = {}) = act("已取消这次邀约") {
        repository.abandonOuting(id)
        onDone()
    }

    /** 只删除待完成的时光草稿（media_item），邀约保留；外键 on delete set null 会自动清空 media_item_id */
    fun deleteDraft(mediaId: String, onDone: () -> Unit = {}) = act("已删除这次时光记录") {
        val epoch = data.value.sessionEpoch
        repository.deleteMedia(mediaId)
        checkSession(epoch)
        repository.refreshOutingState()
        checkSession(epoch)
        onDone()
    }

    fun completePlan(id: String, onDone: () -> Unit = {}) = act("这次约定已完成") {
        repository.completeOuting(id)
        onDone()
    }

    /** 为已完成邀约创建/复用补记草稿，成功后打开补记页（不发成功横幅） */
    fun makeupMemory(id: String, onReady: (PendingOutingMemory) -> Unit) {
        if (_busy.value) return
        viewModelScope.launch {
            _busy.value = true
            noticeStore.clear()
            try {
                val epoch = data.value.sessionEpoch
                val memory = repository.makeupOutingMemory(id)
                checkSession(epoch)
                check(memory.id == id && memory.mediaItemId.isNotBlank()) { "补记记录不匹配" }
                onReady(memory)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                noticeStore.error(error.message ?: "补记打开失败")
            } finally {
                _busy.value = false
            }
        }
    }

    fun saveAndComplete(
        inviteId: String,
        mediaId: String,
        caption: String,
        date: String,
        order: List<AppRepository.MediaEditOrderItem>,
        onDone: (OutingCompleteResult) -> Unit,
    ) {
        act("这次时光已完成") {
            val epoch = data.value.sessionEpoch
            require(inviteId.isNotBlank() && mediaId.isNotBlank() && order.isNotEmpty()) { "补记内容不完整" }
            repository.saveOutingMemory(mediaId, caption, date, order)
            checkSession(epoch)
            val result = repository.completeOuting(inviteId)
            checkSession(epoch)
            check(result.ok && (result.mediaItemId.isBlank() || result.mediaItemId == mediaId)) { "补记未完成，请重试" }
            onDone(result)
        }
    }

    fun keepFavorite(placeId: String, onDone: () -> Unit = {}) {
        act("已收进我们喜欢的地址") {
            repository.favoriteOutingPlace(placeId)
            _favorites.value = _favorites.value + placeId
            onDone()
        }
    }

    fun dropFavorite(placeId: String, onDone: () -> Unit = {}) {
        act("已移出我们喜欢的地址") {
            repository.unfavoriteOutingPlace(placeId)
            _favorites.value = _favorites.value - placeId
            onDone()
        }
    }

    fun saveDraft(
        mediaId: String,
        caption: String,
        date: String,
        existingPartIds: List<String>,
        newUris: List<Uri>,
        onDone: () -> Unit = {},
    ) {
        act("已保存") {
            repository.saveOutingMemory(mediaId, caption, date, existingPartIds, newUris)
            onDone()
        }
    }

    private fun act(success: String, block: suspend () -> Unit) {
        if (_busy.value) return
        viewModelScope.launch {
            _busy.value = true
            noticeStore.clear()
            try {
                block()
                noticeStore.success(success)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (error: Exception) {
                noticeStore.error(error.message ?: "操作失败")
            } finally {
                _busy.value = false
            }
        }
    }
}
