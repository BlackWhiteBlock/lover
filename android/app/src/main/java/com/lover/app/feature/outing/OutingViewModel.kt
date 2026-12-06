package com.lover.app.feature.outing

import android.net.Uri
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.lover.app.core.data.AppRepository
import com.lover.app.core.model.MediaItem
import com.lover.app.core.model.OutingCompleteResult
import com.lover.app.core.model.OutingPlace
import com.lover.app.core.model.PendingOutingMemory
import com.lover.app.core.notice.NoticeStore
import dagger.hilt.android.lifecycle.HiltViewModel
import javax.inject.Inject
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

    fun loadMedia(id: String, onLoaded: (MediaItem) -> Unit) {
        viewModelScope.launch {
            runCatching { repository.loadMedia(id) }
                .onSuccess(onLoaded)
                .onFailure { noticeStore.error(it.message ?: "时光加载失败") }
        }
    }

    fun load() {
        viewModelScope.launch {
            runCatching { repository.refreshOutingState() }
            runCatching { _categories.value = repository.outingPlaceCategories() }
            runCatching { _cities.value = repository.outingCities() }
            runCatching { _visited.value = repository.visitedOutingPlaces().toSet() }
            runCatching { _favorites.value = repository.favoriteOutingPlaces().map { it.id }.toSet() }
            runCatching { _places.value = repository.outingPlaces() }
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
        repository.deleteMedia(mediaId)
        repository.refreshOutingState()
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
                onReady(repository.makeupOutingMemory(id))
            } catch (error: Throwable) {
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
            repository.saveOutingMemory(mediaId, caption, date, order)
            onDone(repository.completeOuting(inviteId))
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
            } catch (error: Throwable) {
                noticeStore.error(error.message ?: "操作失败")
            } finally {
                _busy.value = false
            }
        }
    }
}
