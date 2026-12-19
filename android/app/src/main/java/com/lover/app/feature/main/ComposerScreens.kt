@file:OptIn(ExperimentalMaterial3Api::class)

package com.lover.app.feature.main

import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import com.lover.app.core.media.PickGalleryImageAndVideoMultiple
import com.lover.app.core.media.PickGalleryImageOrVideo
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.AddPhotoAlternate
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.PlayCircle
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import com.lover.app.core.design.LocalMood
import com.lover.app.core.design.LoverDateField
import com.lover.app.core.design.SoftTextField
import com.lover.app.core.data.AppRepository
import com.lover.app.core.media.MediaDraftStore
import com.lover.app.core.media.MediaPickIdentity
import com.lover.app.core.media.MediaTakenDateReader
import com.lover.app.core.media.duplicateMediaNotice
import com.lover.app.core.media.isLocalVideoUri
import com.lover.app.core.media.mediaPickIdentity
import com.lover.app.core.media.mergeMediaPicks
import com.lover.app.core.model.AnniversaryType
import com.lover.app.core.model.LetterType
import com.lover.app.core.model.MediaAssetPart
import com.lover.app.core.model.MediaItem
import com.lover.app.core.model.MediaType
import com.lover.app.core.model.SameDayMediaHint
import java.time.LocalDate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun ComposerHost(
    editor: Editor,
    initialMediaUris: List<Uri>,
    linked: Boolean,
    draftUserId: String,
    draftStore: MediaDraftStore,
    onDismiss: () -> Unit,
    onCheckMedia: (Uri) -> String?,
    onPublishMedia: (List<Uri>, String, String) -> Unit,
    onLookupSameDay: suspend (String) -> List<SameDayMediaHint> = { emptyList() },
    onBrowsePartner: (String) -> Unit = {},
    onIssue: (String) -> Unit,
    onNotice: (String) -> Unit = onIssue,
    onSaveAnniversary: (String, String, AnniversaryType) -> Unit,
    onSaveLetter: (String, String, LetterType, String?, Boolean) -> Unit,
) {
    BackHandler(onBack = onDismiss)
    Box(
        Modifier
            .fillMaxSize()
            .background(LocalMood.current.background),
    ) {
        when (editor) {
            Editor.MEDIA -> MediaComposeScreen(
                userId = draftUserId,
                draftStore = draftStore,
                initialUris = initialMediaUris,
                onClose = onDismiss,
                onCheck = onCheckMedia,
                onPublish = onPublishMedia,
                linked = linked,
                onLookupSameDay = onLookupSameDay,
                onBrowsePartner = onBrowsePartner,
                onIssue = onIssue,
                onNotice = onNotice,
            )
            Editor.ANNIVERSARY -> AnniversaryComposeScreen(
                onClose = onDismiss,
                onSave = onSaveAnniversary,
            )
            Editor.LETTER -> LetterComposeScreen(
                linked = linked,
                onClose = onDismiss,
                onSave = onSaveLetter,
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ComposerScaffold(
    title: String,
    subtitle: String,
    onClose: () -> Unit,
    actionEnabled: Boolean,
    actionLabel: String,
    onAction: () -> Unit,
    showTopAction: Boolean = true,
    secondaryLabel: String? = null,
    onSecondary: (() -> Unit)? = null,
    secondaryEnabled: Boolean = true,
    content: @Composable (PaddingValues) -> Unit,
) {
    val mood = LocalMood.current
    Scaffold(
        containerColor = mood.background,
        topBar = {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(
                        Brush.verticalGradient(listOf(mood.blush.copy(alpha = 0.85f), mood.background)),
                    )
                    .statusBarsPadding()
                    .padding(horizontal = 8.dp, vertical = 6.dp),
            ) {
                Row(
                    Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IconButton(onClick = onClose) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, "返回", tint = mood.accent)
                    }
                    Column(modifier = Modifier.weight(1f).padding(horizontal = 4.dp)) {
                        Text(title, style = MaterialTheme.typography.titleLarge, color = mood.accent)
                        Text(subtitle, style = MaterialTheme.typography.labelSmall, color = mood.stone)
                    }
                    if (showTopAction) {
                        TextButton(
                            onClick = onAction,
                            enabled = actionEnabled,
                            colors = ButtonDefaults.textButtonColors(
                                contentColor = mood.soft,
                                disabledContentColor = mood.stone.copy(alpha = 0.4f),
                            ),
                        ) {
                            Text(actionLabel, fontWeight = FontWeight.SemiBold)
                        }
                    } else {
                        Spacer(Modifier.width(48.dp))
                    }
                }
            }
        },
        bottomBar = {
            Surface(
                color = mood.background.copy(alpha = 0.96f),
                tonalElevation = 0.dp,
                shadowElevation = 0.dp,
            ) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .navigationBarsPadding()
                        .padding(horizontal = 20.dp, vertical = 14.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Button(
                        onClick = onAction,
                        enabled = actionEnabled,
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(52.dp),
                        shape = RoundedCornerShape(22.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = mood.soft,
                            disabledContainerColor = mood.softOutline,
                        ),
                    ) {
                        Text(actionLabel)
                    }
                    if (secondaryLabel != null && onSecondary != null) {
                        TextButton(
                            onClick = onSecondary,
                            enabled = secondaryEnabled,
                            modifier = Modifier.fillMaxWidth(),
                            colors = ButtonDefaults.textButtonColors(contentColor = mood.stone),
                        ) {
                            Text(secondaryLabel)
                        }
                    }
                }
            }
        },
    ) { padding ->
        Box(
            Modifier
                .fillMaxSize()
                .background(Brush.verticalGradient(listOf(mood.background, mood.softSurface.copy(alpha = 0.55f)))),
        ) {
            content(padding)
        }
    }
}

@Composable
private fun SoftEditorChip(
    selected: Boolean,
    onClick: () -> Unit,
    label: String,
) {
    val mood = LocalMood.current
    FilterChip(
        selected = selected,
        onClick = onClick,
        label = { Text(label) },
        shape = RoundedCornerShape(18.dp),
        colors = FilterChipDefaults.filterChipColors(
            selectedContainerColor = mood.blush,
            selectedLabelColor = mood.soft,
            containerColor = Color.White,
            labelColor = mood.stone,
        ),
        border = FilterChipDefaults.filterChipBorder(
            enabled = true,
            selected = selected,
            borderColor = mood.softOutline,
            selectedBorderColor = LocalMood.current.soft.copy(alpha = 0.35f),
        ),
    )
}

private data class SameDayPrompt(val id: String, val caption: String, val count: Int)

private fun sameDayMessage(prompt: SameDayPrompt): String {
    val lead = if (prompt.count > 1) {
        "这一天，TA 一共轻轻留下了 ${prompt.count} 段时光。先带你去最近的一段。"
    } else {
        "这一天，TA 已经轻轻留下了一段时光。"
    }
    val quote = prompt.caption.trim().let { raw ->
        if (raw.isEmpty()) {
            ""
        } else {
            val shown = if (raw.length <= 36) raw else raw.take(36) + "…"
            "\n「$shown」"
        }
    }
    return lead + quote + "\n可以直接走进那一段，把你的照片和想说的话补进去。也可以另起一条，把这一天再写一遍。"
}

private fun mediaProblemSummary(messages: List<String>): String {
    val images = messages.any { it.contains("图片") && it.contains("不能超过") }
    val videos = messages.any { it.contains("视频") && it.contains("不能超过") }
    return when {
        images && videos -> "有照片或视频尺寸过大。照片请上传 30MB 以下，视频请上传 200MB 以下"
        images -> "有照片尺寸过大，请上传 30MB 以下的图片"
        videos -> "有视频尺寸过大，请上传 200MB 以下的视频"
        else -> messages.firstOrNull().orEmpty().ifBlank { "上传失败" }
    }
}

@Composable
fun MediaComposeScreen(
    userId: String,
    draftStore: MediaDraftStore,
    initialUris: List<Uri>,
    onClose: () -> Unit,
    onCheck: (Uri) -> String?,
    onPublish: (List<Uri>, String, String) -> Unit,
    linked: Boolean,
    onLookupSameDay: suspend (String) -> List<SameDayMediaHint>,
    onBrowsePartner: (String) -> Unit,
    onIssue: (String) -> Unit,
    onNotice: (String) -> Unit = onIssue,
) {
    var caption by remember { mutableStateOf("") }
    var date by remember { mutableStateOf(LocalDate.now().toString()) }
    var uris by remember { mutableStateOf(initialUris) }
    var identities by remember { mutableStateOf(List(initialUris.size) { MediaPickIdentity() }) }
    var previewIndex by remember { mutableStateOf<Int?>(null) }
    var resumed by remember { mutableStateOf(false) }
    var ready by remember { mutableStateOf(false) }
    var publishing by remember { mutableStateOf(false) }
    var closing by remember { mutableStateOf(false) }
    var confirmAbandon by remember { mutableStateOf(false) }
    var sameDay by remember { mutableStateOf<SameDayPrompt?>(null) }
    var skipSameDay by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }
    var flagged by remember { mutableStateOf(setOf<Int>()) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val remaining = (ComposerMaxMediaPick - uris.size).coerceAtLeast(0)
    val hasContent = caption.isNotBlank() || uris.isNotEmpty()

    LaunchedEffect(userId) {
        val draft = withContext(Dispatchers.IO) { draftStore.load(userId) }
        if (draft != null) {
            caption = draft.caption
            if (draft.date.isNotBlank()) date = draft.date
            uris = draft.uris
            identities = draft.identities
            resumed = true
        } else if (initialUris.isNotEmpty()) {
            uris = initialUris
            identities = initialUris.map { MediaPickIdentity() }
        }
        ready = true
    }
    LaunchedEffect(caption, date, uris, identities, ready, closing) {
        if (!ready || closing || publishing) return@LaunchedEffect
        val saved = withContext(Dispatchers.IO) { draftStore.save(userId, caption, date, uris, identities) }
        if (saved != null) {
            val next = saved.uris.map { it.toString() }
            if (next != uris.map { it.toString() }) uris = saved.uris
            if (saved.identities != identities) identities = saved.identities
        }
    }

    fun leave() {
        if (publishing || closing) return
        closing = true
        scope.launch {
            withContext(Dispatchers.IO) { draftStore.save(userId, caption, date, uris, identities) }
            onClose()
        }
    }

    fun prefillDateFromFirst(selected: List<Uri>) {
        val first = selected.firstOrNull() ?: return
        scope.launch {
            val taken = withContext(Dispatchers.IO) {
                MediaTakenDateReader.readLocalDate(context, first)
            } ?: return@launch
            date = taken.toString()
        }
    }

    fun mergePicked(more: List<Uri>) {
        if (more.isEmpty() || publishing) return
        val wasEmpty = uris.isEmpty()
        val snapshotUris = uris
        val snapshotIdentities = identities
        scope.launch {
            val merged = withContext(Dispatchers.IO) {
                mergeMediaPicks(context, snapshotUris, snapshotIdentities, more, ComposerMaxMediaPick)
            }
            uris = merged.uris
            identities = merged.identities
            errorText = null
            flagged = emptySet()
            duplicateMediaNotice(merged.skipped)?.let(onNotice)
            if (wasEmpty) prefillDateFromFirst(merged.uris)
        }
    }

    fun publish() {
        if (publishing || uris.isEmpty()) return
        publishing = true
        errorText = null
        flagged = emptySet()
        val snapshotUris = uris
        val snapshotCaption = caption
        val snapshotDate = date
        scope.launch {
            val problems = withContext(Dispatchers.IO) {
                snapshotUris.mapIndexedNotNull { index, uri -> onCheck(uri)?.let { index to it } }
            }
            if (problems.isNotEmpty()) {
                flagged = problems
                    .filter { (_, message) -> message.contains("不能超过") }
                    .map { it.first }
                    .toSet()
                val summary = mediaProblemSummary(problems.map { it.second })
                errorText = summary
                onIssue(summary)
                publishing = false
                return@launch
            }
            val forceNew = skipSameDay
            skipSameDay = false
            if (linked && !forceNew) {
                val hits = withContext(Dispatchers.IO) {
                    runCatching { onLookupSameDay(snapshotDate) }.getOrDefault(emptyList())
                }
                val first = hits.firstOrNull { it.id.isNotBlank() }
                if (first != null) {
                    sameDay = SameDayPrompt(first.id, first.caption, hits.size)
                    publishing = false
                    return@launch
                }
            }
            val failure = withContext(Dispatchers.IO) {
                runCatching { onPublish(snapshotUris, snapshotCaption, snapshotDate) }.exceptionOrNull()
            }
            if (failure != null) {
                val message = failure.message ?: "上传失败"
                errorText = message
                onIssue(message)
                publishing = false
                return@launch
            }
            closing = true
            onClose()
        }
    }

    val pickMultiple = rememberLauncherForActivityResult(
        PickGalleryImageAndVideoMultiple(ComposerMaxMediaPick),
    ) { more -> mergePicked(more) }
    val pickSingle = rememberLauncherForActivityResult(PickGalleryImageOrVideo()) { uri ->
        if (uri != null) mergePicked(listOf(uri))
    }
    fun launchPick() {
        if (remaining <= 0 || publishing) return
        if (remaining == 1) pickSingle.launch(Unit) else pickMultiple.launch(Unit)
    }

    BackHandler(enabled = sameDay != null) { sameDay = null }
    BackHandler(enabled = confirmAbandon) { confirmAbandon = false }
    BackHandler(enabled = sameDay == null && !confirmAbandon, onBack = ::leave)

    val mood = LocalMood.current
    ComposerScaffold(
        title = if (mood.solo) "存下这一刻的时光" else "存下这些属于我们的时光",
        subtitle = when {
            resumed && hasContent -> "继续上次未完成的时光"
            uris.isEmpty() -> "添加照片或视频"
            else -> "已选 ${uris.size} 项 · 点击预览 · 长按排序"
        },
        onClose = ::leave,
        actionEnabled = uris.isNotEmpty() && !publishing,
        actionLabel = if (publishing) "上传中…" else "存下这段时光",
        onAction = ::publish,
        showTopAction = false,
        secondaryLabel = "放弃",
        onSecondary = { confirmAbandon = true },
        secondaryEnabled = !publishing,
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            if (uris.isEmpty()) {
                Surface(
                    onClick = ::launchPick,
                    shape = RoundedCornerShape(28.dp),
                    color = LocalMood.current.softSurface,
                    border = BorderStroke(1.dp, LocalMood.current.softOutline),
                    modifier = Modifier.fillMaxWidth().height(180.dp),
                ) {
                    Column(
                        Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.Center,
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Box(
                            Modifier.size(56.dp).background(LocalMood.current.blush, CircleShape),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(Icons.Rounded.AddPhotoAlternate, null, tint = LocalMood.current.soft, modifier = Modifier.size(28.dp))
                        }
                        Spacer(Modifier.height(12.dp))
                        Text("添加照片或视频", fontWeight = FontWeight.SemiBold, color = LocalMood.current.accent)
                        Text("最多 $ComposerMaxMediaPick 项，支持混选", style = MaterialTheme.typography.bodySmall, color = LocalMood.current.stone)
                    }
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    ReorderableMediaDraftGrid(
                        cells = uris.map { MediaDraftCell.Local(it) },
                        canReorder = uris.size > 1 && !publishing,
                        onReorder = { from, to ->
                            uris = uris.toMutableList().apply { add(to, removeAt(from)) }
                            if (from in identities.indices && to in identities.indices) {
                                identities = identities.toMutableList().apply { add(to, removeAt(from)) }
                            }
                            flagged = emptySet()
                        },
                        onPreview = { previewIndex = it },
                        canRemoveAt = { !publishing },
                        onRemoveAt = { index ->
                            uris = uris.toMutableList().also { it.removeAt(index) }
                            identities = identities.toMutableList().also { if (index in it.indices) it.removeAt(index) }
                            flagged = emptySet()
                            errorText = null
                        },
                        flagged = flagged,
                    )
                    Text(
                        "长按拖动可调整顺序",
                        style = MaterialTheme.typography.bodySmall,
                        color = LocalMood.current.stone,
                    )
                }
                if (remaining > 0) {
                    TextButton(
                        onClick = ::launchPick,
                        colors = ButtonDefaults.textButtonColors(contentColor = LocalMood.current.soft),
                    ) {
                        Icon(Icons.Rounded.AddPhotoAlternate, null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("继续添加（还可 $remaining 项）")
                    }
                }
            }

            SoftTextField(
                value = caption,
                onValueChange = {
                    caption = it.take(200)
                    errorText = null
                },
                label = "这一刻想说…",
                placeholder = "写给这段时光的一句话",
                singleLine = false,
                minLines = 3,
                modifier = Modifier.fillMaxWidth(),
            )
            LoverDateField(
                value = date,
                onValueChange = { date = it },
                label = "记录日期",
                maxDate = LocalDate.now(),
                modifier = Modifier.fillMaxWidth(),
                supportingText = "优先使用第一张照片的拍摄日期，可手动修改",
            )
            errorText?.let { message ->
                Text(message, color = Color(0xFFE25C5C), style = MaterialTheme.typography.bodySmall)
            }
        }
    }

    if (confirmAbandon) {
        AlertDialog(
            onDismissRequest = { confirmAbandon = false },
            title = { Text("放弃这次创建？") },
            text = { Text("已选的照片、视频和文字会从这台手机上删除。", color = mood.stone) },
            confirmButton = {
                TextButton(onClick = {
                    confirmAbandon = false
                    closing = true
                    scope.launch {
                        withContext(Dispatchers.IO) { draftStore.discard(userId) }
                        onClose()
                    }
                }) { Text("放弃", color = Color(0xFFE25C5C)) }
            },
            dismissButton = {
                TextButton(onClick = { confirmAbandon = false }) { Text("继续编辑") }
            },
        )
    }

    sameDay?.let { prompt ->
        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.45f))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = { sameDay = null },
                ),
            contentAlignment = Alignment.Center,
        ) {
            Surface(
                onClick = {},
                shape = RoundedCornerShape(24.dp),
                color = mood.background,
                modifier = Modifier.fillMaxWidth(0.86f),
            ) {
                Column(
                    Modifier.padding(22.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Text(
                        "这一天，已经有 TA 的时光",
                        style = MaterialTheme.typography.titleMedium,
                        color = mood.accent,
                    )
                    Text(
                        sameDayMessage(prompt),
                        style = MaterialTheme.typography.bodySmall,
                        color = mood.stone,
                    )
                    Surface(
                        onClick = {
                            val id = prompt.id
                            sameDay = null
                            closing = true
                            scope.launch {
                                withContext(Dispatchers.IO) { draftStore.save(userId, caption, date, uris, identities) }
                                onBrowsePartner(id)
                                onClose()
                            }
                        },
                        shape = RoundedCornerShape(22.dp),
                        color = mood.accent,
                        modifier = Modifier.fillMaxWidth().height(44.dp),
                    ) {
                        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text("去 TA 的时光里", color = Color.White)
                        }
                    }
                    Surface(
                        onClick = {
                            sameDay = null
                            skipSameDay = true
                            publish()
                        },
                        shape = RoundedCornerShape(22.dp),
                        color = mood.blush,
                        modifier = Modifier.fillMaxWidth().height(44.dp),
                    ) {
                        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text("仍然新建一条", color = mood.accent)
                        }
                    }
                    TextButton(
                        onClick = { sameDay = null },
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text("先留在这里", color = mood.stone)
                    }
                }
            }
        }
    }

    previewIndex?.let { index ->
        val assets = uris.mapIndexed { i, uri ->
            val isVideo = isLocalVideoUri(context, uri)
            MediaAssetPart(
                id = "local-$i",
                type = if (isVideo) MediaType.VIDEO else MediaType.IMAGE,
                assetId = "local-$i",
                url = uri.toString(),
                sortOrder = i,
            )
        }
        MediaPreviewDialog(
            assets = assets,
            initialIndex = index.coerceIn(0, assets.lastIndex),
            caption = caption,
            mediaDate = date,
            onDismiss = { previewIndex = null },
        )
    }
}

@Composable
fun MediaEditScreen(
    item: MediaItem,
    currentUserId: String?,
    onClose: () -> Unit,
    onSave: (
        caption: String,
        date: String?,
        assetOrder: List<AppRepository.MediaEditOrderItem>?,
    ) -> Unit,
    onDelete: () -> Unit,
    onNotice: (String) -> Unit = {},
) {
    val isOwner = !currentUserId.isNullOrBlank() && item.uploaderId == currentUserId
    // 照片、日期双方都能改。删除整条只有创建者可以；未完成的去哪玩草稿双方都能删。
    val canEditMedia = true
    val canDelete = isOwner || item.origin == "outing"
    var caption by rememberSaveable(item.id) { mutableStateOf(item.caption) }
    var date by rememberSaveable(item.id) { mutableStateOf(item.mediaDate) }
    val initialCells = remember(item.id) {
        item.assets.sortedBy { it.sortOrder }.map { MediaDraftCell.Remote(it) as MediaDraftCell }
    }
    var cells by remember(item.id) { mutableStateOf(initialCells) }
    var previewIndex by remember { mutableStateOf<Int?>(null) }
    var confirmDelete by remember { mutableStateOf(false) }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val totalCount = cells.size
    val remaining = (ComposerMaxMediaPick - totalCount).coerceAtLeast(0)
    val mediaDirty = cells.map { it.key } != initialCells.map { it.key }
    val dirty = caption.trim() != item.caption.trim()
        || (canEditMedia && date != item.mediaDate)
        || mediaDirty

    val pickMultiple = rememberLauncherForActivityResult(
        PickGalleryImageAndVideoMultiple(ComposerMaxMediaPick),
    ) { more ->
        if (more.isEmpty() || !canEditMedia) return@rememberLauncherForActivityResult
        val snapshot = cells
        scope.launch {
            val merged = withContext(Dispatchers.IO) {
                mergeLocalMediaCells(context, snapshot, more, ComposerMaxMediaPick)
            }
            cells = merged.first
            duplicateMediaNotice(merged.second)?.let(onNotice)
        }
    }
    val pickSingle = rememberLauncherForActivityResult(PickGalleryImageOrVideo()) { uri ->
        if (uri != null && remaining > 0 && canEditMedia) {
            val snapshot = cells
            scope.launch {
                val merged = withContext(Dispatchers.IO) {
                    mergeLocalMediaCells(context, snapshot, listOf(uri), ComposerMaxMediaPick)
                }
                cells = merged.first
                duplicateMediaNotice(merged.second)?.let(onNotice)
            }
        }
    }
    fun openPicker() {
        if (!canEditMedia || remaining <= 0) return
        if (remaining == 1) pickSingle.launch(Unit) else pickMultiple.launch(Unit)
    }

    ComposerScaffold(
        title = "编辑时光",
        subtitle = if (canEditMedia) "可修改描述与媒体 · 长按拖动排序" else "仅可修改文字描述",
        onClose = onClose,
        actionEnabled = dirty && totalCount > 0,
        actionLabel = "保存",
        onAction = {
            val order = if (canEditMedia && mediaDirty) {
                cells.map { cell ->
                    when (cell) {
                        is MediaDraftCell.Remote ->
                            AppRepository.MediaEditOrderItem.Existing(cell.part.id)
                        is MediaDraftCell.Local ->
                            AppRepository.MediaEditOrderItem.New(cell.uri)
                    }
                }
            } else {
                null
            }
            onSave(
                caption,
                if (canEditMedia && date != item.mediaDate) date else null,
                order,
            )
        },
        showTopAction = false,
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            if (totalCount == 0) {
                Text("至少需要保留一张照片或视频", color = MaterialTheme.colorScheme.error)
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    ReorderableMediaDraftGrid(
                        cells = cells,
                        canReorder = canEditMedia && cells.size > 1,
                        onReorder = { from, to ->
                            cells = cells.toMutableList().apply { add(to, removeAt(from)) }
                        },
                        onPreview = { previewIndex = it },
                        canRemoveAt = { index ->
                            when (val cell = cells.getOrNull(index)) {
                                is MediaDraftCell.Remote -> canEditMedia && totalCount > 1
                                is MediaDraftCell.Local -> true
                                null -> false
                            }
                        },
                        onRemoveAt = { index ->
                            cells = cells.toMutableList().also { it.removeAt(index) }
                        },
                    )
                    if (canEditMedia && cells.size > 1) {
                        Text(
                            "长按拖动可调整顺序",
                            style = MaterialTheme.typography.bodySmall,
                            color = LocalMood.current.stone,
                        )
                    }
                }
            }
            if (canEditMedia && remaining > 0) {
                TextButton(
                    onClick = ::openPicker,
                    colors = ButtonDefaults.textButtonColors(contentColor = LocalMood.current.soft),
                ) {
                    Icon(Icons.Rounded.AddPhotoAlternate, null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("继续添加（还可 $remaining 项）")
                }
            }

            SoftTextField(
                value = caption,
                onValueChange = { caption = it.take(200) },
                label = "这一刻想说…",
                placeholder = "写给这段时光的一句话",
                singleLine = false,
                minLines = 3,
                modifier = Modifier.fillMaxWidth(),
            )
            if (canEditMedia) {
                LoverDateField(
                    value = date,
                    onValueChange = { date = it },
                    label = "记录日期",
                    maxDate = LocalDate.now(),
                    modifier = Modifier.fillMaxWidth(),
                    supportingText = "双方都可以修改记录日期",
                )
            } else {
                Surface(
                    shape = RoundedCornerShape(22.dp),
                    color = LocalMood.current.softSurface,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 16.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text("记录日期", color = LocalMood.current.stone)
                        Text(date, color = LocalMood.current.accent, fontWeight = FontWeight.Medium)
                    }
                }
            }

            if (canDelete) {
                OutlinedButton(
                    onClick = { confirmDelete = true },
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(22.dp),
                    colors = ButtonDefaults.outlinedButtonColors(
                        contentColor = MaterialTheme.colorScheme.error,
                    ),
                ) {
                    Text("删除这段时光")
                }
            }
        }
    }

    previewIndex?.let { index ->
        val previewAssets = cells.mapIndexed { i, cell ->
            when (cell) {
                is MediaDraftCell.Remote -> cell.part.copy(
                    url = cell.part.url.ifBlank { cell.part.previewUrl },
                    sortOrder = i,
                )
                is MediaDraftCell.Local -> {
                    val isVideo = isLocalVideoUri(context, cell.uri)
                    MediaAssetPart(
                        id = "new-$i",
                        type = if (isVideo) MediaType.VIDEO else MediaType.IMAGE,
                        assetId = "new-$i",
                        url = cell.uri.toString(),
                        sortOrder = i,
                    )
                }
            }
        }
        MediaPreviewDialog(
            assets = previewAssets,
            initialIndex = index.coerceIn(0, previewAssets.lastIndex.coerceAtLeast(0)),
            caption = caption,
            mediaDate = date,
            onDismiss = { previewIndex = null },
        )
    }

    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            shape = RoundedCornerShape(28.dp),
            containerColor = LocalMood.current.background,
            title = { Text("删除这段时光？") },
            text = { Text("将删除整条时光及其中的全部照片/视频，确认删除吗？", color = LocalMood.current.stone) },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmDelete = false
                        onDelete()
                    },
                    colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error),
                ) { Text("删除") }
            },
            dismissButton = {
                TextButton(
                    onClick = { confirmDelete = false },
                    colors = ButtonDefaults.textButtonColors(
                        contentColor = LocalMood.current.stone,
                    ),
                ) { Text("取消") }
            },
        )
    }
}

@Composable
fun AnniversaryComposeScreen(
    onClose: () -> Unit,
    onSave: (String, String, AnniversaryType) -> Unit,
) {
    var title by rememberSaveable { mutableStateOf("") }
    var date by rememberSaveable { mutableStateOf(LocalDate.now().plusMonths(1).toString()) }
    var type by rememberSaveable { mutableStateOf(AnniversaryType.YEARLY) }

    val mood = LocalMood.current
    ComposerScaffold(
        title = "新建纪念日",
        subtitle = if (mood.solo) "把重要的日子好好放进日历" else "把重要的日子好好放进我们的日历",
        onClose = onClose,
        actionEnabled = title.isNotBlank(),
        actionLabel = "保存",
        onAction = { onSave(title, date, type) },
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Surface(
                shape = RoundedCornerShape(28.dp),
                color = mood.blush.copy(alpha = 0.65f),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Row(
                    Modifier.padding(20.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Box(
                        Modifier.size(52.dp).background(Color.White.copy(alpha = 0.7f), CircleShape),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Rounded.Favorite, null, tint = mood.soft)
                    }
                    Column {
                        Text("纪念类型", fontWeight = FontWeight.SemiBold, color = mood.accent)
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                SoftEditorChip(type == AnniversaryType.YEARLY, { type = AnniversaryType.YEARLY }, "年度纪念")
                SoftEditorChip(type == AnniversaryType.MILESTONE, { type = AnniversaryType.MILESTONE }, "里程碑")
            }
            SoftTextField(
                value = title,
                onValueChange = { title = it.take(30) },
                label = "纪念日名称",
                placeholder = "例如：正式在一起",
                modifier = Modifier.fillMaxWidth(),
            )
            LoverDateField(
                value = date,
                onValueChange = { date = it },
                label = "纪念日期",
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

@Composable
fun AnniversaryEditScreen(
    item: com.lover.app.core.model.Anniversary,
    onClose: () -> Unit,
    onSave: (String, String, AnniversaryType) -> Unit,
    onDelete: () -> Unit,
) {
    var title by rememberSaveable { mutableStateOf(item.title) }
    var date by rememberSaveable { mutableStateOf(item.date) }
    var type by rememberSaveable { mutableStateOf(item.type) }
    var confirmDelete by rememberSaveable { mutableStateOf(false) }

    val mood = LocalMood.current
    ComposerScaffold(
        title = "编辑纪念日",
        subtitle = "修改这个重要的日子",
        onClose = onClose,
        actionEnabled = title.isNotBlank(),
        actionLabel = "保存",
        onAction = { onSave(title, date, type) },
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Surface(
                shape = RoundedCornerShape(28.dp),
                color = mood.blush.copy(alpha = 0.65f),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Row(
                    Modifier.padding(20.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Box(
                        Modifier.size(52.dp).background(Color.White.copy(alpha = 0.7f), CircleShape),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Rounded.Favorite, null, tint = mood.soft)
                    }
                    Column {
                        Text("纪念类型", fontWeight = FontWeight.SemiBold, color = mood.accent)
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                SoftEditorChip(type == AnniversaryType.YEARLY, { type = AnniversaryType.YEARLY }, "年度纪念")
                SoftEditorChip(type == AnniversaryType.MILESTONE, { type = AnniversaryType.MILESTONE }, "里程碑")
            }
            SoftTextField(
                value = title,
                onValueChange = { title = it.take(30) },
                label = "纪念日名称",
                placeholder = "例如：正式在一起",
                modifier = Modifier.fillMaxWidth(),
            )
            LoverDateField(
                value = date,
                onValueChange = { date = it },
                label = "纪念日期",
                modifier = Modifier.fillMaxWidth(),
            )
            Spacer(Modifier.height(12.dp))
            if (confirmDelete) {
                AlertDialog(
                    onDismissRequest = { confirmDelete = false },
                    shape = RoundedCornerShape(28.dp),
                    containerColor = mood.background,
                    title = { Text("确认删除") },
                    text = { Text("删除后无法恢复，确定要删除「${item.title}」吗？") },
                    confirmButton = {
                        TextButton(
                            onClick = onDelete,
                            colors = ButtonDefaults.textButtonColors(contentColor = Color(0xFFC45C5C)),
                        ) { Text("删除") }
                    },
                    dismissButton = {
                        TextButton(
                            onClick = { confirmDelete = false },
                            colors = ButtonDefaults.textButtonColors(contentColor = mood.stone),
                        ) { Text("取消") }
                    },
                )
            } else {
                OutlinedButton(
                    onClick = { confirmDelete = true },
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(22.dp),
                    border = BorderStroke(1.dp, Color(0xFFC45C5C).copy(alpha = 0.5f)),
                    colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFC45C5C)),
                ) {
                    Icon(Icons.Rounded.Delete, null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("删除此纪念日")
                }
            }
        }
    }
}

@Composable
fun LetterComposeScreen(
    linked: Boolean,
    onClose: () -> Unit,
    onSave: (String, String, LetterType, String?, Boolean) -> Unit,
) {
    var title by rememberSaveable { mutableStateOf("") }
    var content by rememberSaveable { mutableStateOf("") }
    var type by rememberSaveable {
        mutableStateOf(if (linked) LetterType.INSTANT else LetterType.CAPSULE)
    }
    var unlockDate by rememberSaveable { mutableStateOf(LocalDate.now().plusMonths(1).toString()) }
    var unlockOnPartnerBind by rememberSaveable { mutableStateOf(false) }

    ComposerScaffold(
        title = "写给 TA",
        subtitle = if (type == LetterType.INSTANT) "即刻送达的一封情书" else "封存到未来的时间胶囊",
        onClose = onClose,
        actionEnabled = title.isNotBlank() && content.isNotBlank(),
        actionLabel = if (type == LetterType.CAPSULE) "封存" else "寄出",
        onAction = {
            onSave(
                title,
                content,
                type,
                unlockDate.takeIf { type == LetterType.CAPSULE && !unlockOnPartnerBind },
                type == LetterType.CAPSULE && unlockOnPartnerBind,
            )
        },
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                SoftEditorChip(
                    selected = type == LetterType.INSTANT,
                    onClick = { if (linked) type = LetterType.INSTANT },
                    label = "即时信",
                )
                SoftEditorChip(type == LetterType.CAPSULE, { type = LetterType.CAPSULE }, "时间胶囊")
            }
            if (!linked) {
                Text("未绑定另一半时，只能写时间胶囊", color = LocalMood.current.stone, style = MaterialTheme.typography.bodySmall)
            }
            SoftTextField(
                value = title,
                onValueChange = { title = it.take(40) },
                label = "标题",
                placeholder = "给这封信起个名字",
                modifier = Modifier.fillMaxWidth(),
            )
            SoftTextField(
                value = content,
                onValueChange = { content = it },
                label = "想对 TA 说的话",
                placeholder = "写下此刻的心意…",
                singleLine = false,
                minLines = 10,
                modifier = Modifier.fillMaxWidth(),
            )
            if (type == LetterType.CAPSULE) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    androidx.compose.material3.Checkbox(
                        checked = unlockOnPartnerBind,
                        onCheckedChange = { unlockOnPartnerBind = it },
                        colors = androidx.compose.material3.CheckboxDefaults.colors(
                            checkedColor = LocalMood.current.soft,
                        ),
                    )
                    Text("在绑定另一半以后，自动开启", color = LocalMood.current.stone)
                }
                if (!unlockOnPartnerBind) {
                    LoverDateField(
                        value = unlockDate,
                        onValueChange = { unlockDate = it },
                        label = "解锁日期",
                        minDate = LocalDate.now().plusDays(1),
                        modifier = Modifier.fillMaxWidth(),
                        supportingText = "到期前双方都无法阅读正文",
                    )
                }
            }
        }
    }
}
