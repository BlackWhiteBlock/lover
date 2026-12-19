package com.lover.app.core.data

import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** 网络和签名都在锁外执行；列表写入成功后才推进同代请求的游标和年份。 */
internal class MediaPages(private val session: () -> Long) {
    class Request(val owner: Long, val year: Int?, val cursor: String?)

    private val mutex = Mutex()
    private var owner = session()
    private var active: Request? = null
    private var cursor: String? = null
    private val selected = MutableStateFlow<Int?>(null)
    private val more = MutableStateFlow(false)
    val year = selected.asStateFlow()
    val hasMore = more.asStateFlow()

    suspend fun resetIfChanged() = mutex.withLock { syncOwner() }

    private fun syncOwner() {
        val current = session()
        if (owner == current) return
        owner = current
        active = null
        cursor = null
        more.value = false
        selected.value = null
    }

    suspend fun first(year: Int? = null, changeFilter: Boolean = false): Request = mutex.withLock {
        syncOwner()
        val target = when {
            changeFilter -> year
            active != null -> active?.year // null 本身代表「全部年份」
            else -> selected.value
        }
        Request(owner, target, null).also { active = it }
    }

    suspend fun next(): Request? = mutex.withLock {
        syncOwner()
        if (active != null || cursor == null) return null
        Request(owner, selected.value, cursor).also { active = it }
    }

    suspend fun commit(request: Request, next: String?, publish: suspend () -> Unit): Boolean =
        mutex.withLock {
            syncOwner()
            if (request !== active) return false
            publish()
            syncOwner()
            if (request !== active) return false
            cursor = next?.takeUnless { it == request.cursor }
            more.value = cursor != null
            selected.value = request.year
            active = null
            true
        }

    suspend fun finish(request: Request) = withContext(NonCancellable) {
        mutex.withLock { if (active === request) active = null }
    }
}
