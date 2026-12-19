package com.lover.app.feature.main

import android.content.Context
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.PlayCircle
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import com.lover.app.core.design.LocalMood
import com.lover.app.core.media.LocalMediaThumb
import com.lover.app.core.media.MediaPickIdentity
import com.lover.app.core.media.PickGalleryImageAndVideoMultiple
import com.lover.app.core.media.PickGalleryImageOrVideo
import com.lover.app.core.media.duplicateMediaNotice
import com.lover.app.core.media.isLocalVideoUri
import com.lover.app.core.media.launchGallerySafely
import com.lover.app.core.media.listMediaImageRequest
import com.lover.app.core.media.mediaResult
import com.lover.app.core.media.mergeMediaPicks
import com.lover.app.core.model.MediaAssetPart
import com.lover.app.core.model.MediaType
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyGridState

internal const val ComposerMaxMediaPick = 20

@Composable
internal fun rememberMediaPicker(
    remaining: Int,
    onError: (String) -> Unit,
    onPicked: (List<Uri>) -> Unit,
): () -> Unit {
    val multiple = rememberLauncherForActivityResult(
        remember { PickGalleryImageAndVideoMultiple(ComposerMaxMediaPick) },
    ) { if (it.isNotEmpty()) onPicked(it) }
    val single = rememberLauncherForActivityResult(remember { PickGalleryImageOrVideo() }) {
        if (it != null) onPicked(listOf(it))
    }
    return {
        if (remaining > 0) {
            launchGallerySafely(onError) {
                if (remaining == 1) single.launch(Unit) else multiple.launch(Unit)
            }
        }
    }
}

internal data class MediaCellPicker(
    val merging: Boolean,
    val duplicateKeys: Set<String> = emptySet(),
    val duplicateFlashToken: Int = 0,
    val launch: () -> Unit,
)

internal data class LocalMediaMergeResult(
    val cells: List<MediaDraftCell>,
    val skipped: Int,
    val duplicateKeys: Set<String>,
)

/** 编辑和补记共用同一套判重流程。长耗时读取返回时只允许提交给原来那一版网格。 */
@Composable
internal fun rememberMediaCellPicker(
    cells: List<MediaDraftCell>,
    enabled: () -> Boolean,
    onChange: (List<MediaDraftCell>) -> Unit,
    onNotice: (String) -> Unit,
): MediaCellPicker {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var merging by remember { mutableStateOf(false) }
    var duplicateKeys by remember { mutableStateOf<Set<String>>(emptySet()) }
    var duplicateFlashToken by remember { mutableIntStateOf(0) }
    val latestCells by rememberUpdatedState(cells)
    val canEdit by rememberUpdatedState(enabled)
    val launch = rememberMediaPicker(ComposerMaxMediaPick - cells.size, onNotice) { incoming ->
        if (merging || !canEdit()) return@rememberMediaPicker
        merging = true
        scope.launch {
            try {
                val result = mediaResult {
                    withContext(Dispatchers.IO) {
                        mergeLocalMediaCells(context, cells, incoming, ComposerMaxMediaPick)
                    }
                }
                if (!canEdit() || latestCells !== cells) return@launch
                result.onSuccess { merged ->
                    onChange(merged.cells)
                    if (merged.duplicateKeys.isNotEmpty()) {
                        duplicateKeys = merged.duplicateKeys
                        duplicateFlashToken += 1
                    }
                    duplicateMediaNotice(merged.skipped)?.let(onNotice)
                }.onFailure { onNotice("无法读取所选照片或视频，请重新选择") }
            } finally {
                merging = false
            }
        }
    }
    return MediaCellPicker(merging, duplicateKeys, duplicateFlashToken) { if (!merging && canEdit()) launch() }
}

internal fun mergeLocalMediaCells(
    context: Context,
    cells: List<MediaDraftCell>,
    incoming: List<Uri>,
    limit: Int,
): LocalMediaMergeResult {
    val locals = cells.filterIsInstance<MediaDraftCell.Local>()
    val merged = mergeMediaPicks(
        context, locals.map { it.uri }, locals.map { it.identity }, incoming, limit - cells.size + locals.size,
    )
    val added = (locals.size until merged.uris.size).map { index ->
        MediaDraftCell.Local(merged.uris[index], merged.identities[index])
    }
    val duplicateKeys = merged.duplicateUris.map { MediaDraftCell.Local(it).key }.toSet()
    return LocalMediaMergeResult(cells + added, merged.skipped, duplicateKeys)
}

internal sealed class MediaDraftCell {
    abstract val key: String

    data class Local(
        val uri: Uri,
        val identity: MediaPickIdentity = MediaPickIdentity(),
    ) : MediaDraftCell() {
        override val key: String get() = "local:${uri}"
    }

    data class Remote(val part: MediaAssetPart) : MediaDraftCell() {
        override val key: String
            get() = "remote:${part.id.ifBlank { part.assetId }}"
    }
}

internal fun mediaPreviewAssets(context: Context, cells: List<MediaDraftCell>): List<MediaAssetPart> =
    cells.mapIndexed { index, cell ->
        when (cell) {
            is MediaDraftCell.Remote -> cell.part.copy(
                url = cell.part.url.ifBlank { cell.part.previewUrl },
                sortOrder = index,
            )
            is MediaDraftCell.Local -> MediaAssetPart(
                id = "local-$index",
                type = if (isLocalVideoUri(context, cell.uri)) MediaType.VIDEO else MediaType.IMAGE,
                assetId = "local-$index",
                url = cell.uri.toString(),
                sortOrder = index,
            )
        }
    }

@Composable
internal fun ReorderableMediaDraftGrid(
    cells: List<MediaDraftCell>,
    canReorder: Boolean,
    onReorder: (from: Int, to: Int) -> Unit,
    onPreview: (index: Int) -> Unit,
    canRemoveAt: (index: Int) -> Boolean,
    onRemoveAt: (index: Int) -> Unit,
    flagged: Set<Int> = emptySet(),
    duplicateKeys: Set<String> = emptySet(),
    duplicateFlashToken: Int = 0,
) {
    if (cells.isEmpty()) return

    val context = LocalContext.current
    val haptics = LocalHapticFeedback.current
    val gridState = rememberLazyGridState()
    val latestMove by rememberUpdatedState(onReorder)
    val latestCells by rememberUpdatedState(cells)
    val enabled by rememberUpdatedState(canReorder)
    val reorderState = rememberReorderableLazyGridState(gridState) { from, to ->
        if (enabled && latestCells.getOrNull(from.index)?.key == from.key &&
            latestCells.getOrNull(to.index)?.key == to.key
        ) {
            latestMove(from.index, to.index)
        }
    }
    var draggingKey by remember { mutableStateOf<String?>(null) }

    BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
        val gap = 8.dp
        val cellSize = (maxWidth - gap * 2) / 3
        val rows = (cells.size + 2) / 3
        val gridHeight = cellSize * rows + gap * (rows - 1).coerceAtLeast(0)

        LazyVerticalGrid(
            columns = GridCells.Fixed(3),
            state = gridState,
            userScrollEnabled = false,
            horizontalArrangement = Arrangement.spacedBy(gap),
            verticalArrangement = Arrangement.spacedBy(gap),
            modifier = Modifier
                .fillMaxWidth()
                .height(gridHeight),
        ) {
            itemsIndexed(cells, key = { _, cell -> cell.key }) { index, cell ->
                ReorderableItem(reorderState, key = cell.key) { isDragging ->
                    LaunchedEffect(isDragging, cell.key) {
                        if (isDragging) {
                            draggingKey = cell.key
                            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        } else if (draggingKey == cell.key) {
                            draggingKey = null
                        }
                    }
                    val scale by animateFloatAsState(
                        targetValue = if (isDragging) 1.08f else 1f,
                        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
                        label = "mediaDragScale",
                    )
                    val isDuplicate = duplicateFlashToken > 0 && cell.key in duplicateKeys
                    val flashProgress = remember(cell.key) { Animatable(0f) }
                    LaunchedEffect(duplicateFlashToken, isDuplicate) {
                        if (isDuplicate) {
                            flashProgress.snapTo(0f)
                            repeat(2) {
                                flashProgress.animateTo(1f, tween(durationMillis = 180))
                                flashProgress.animateTo(0f, tween(durationMillis = 200))
                            }
                        } else {
                            flashProgress.snapTo(0f)
                        }
                    }
                    val flash = flashProgress.value
                    val accent = LocalMood.current.accent
                    val overLimit = index in flagged
                    val effectiveScale = if (isDragging) scale else 1f + flash * 0.03f
                    Box(
                        modifier = Modifier
                            .aspectRatio(1f)
                            .then(
                                when {
                                    overLimit -> Modifier.border(2.dp, Color(0xFFE25C5C), RoundedCornerShape(16.dp))
                                    flash > 0.01f -> Modifier.border(2.5.dp, accent.copy(alpha = flash), RoundedCornerShape(16.dp))
                                    else -> Modifier
                                },
                            )
                            .graphicsLayer {
                                scaleX = effectiveScale
                                scaleY = effectiveScale
                                alpha = if (draggingKey != null && !isDragging) 0.72f else 1f
                            }
                            .clip(RoundedCornerShape(16.dp))
                            .background(LocalMood.current.blush)
                            .then(
                                if (canReorder) {
                                    Modifier.longPressDraggableHandle()
                                } else {
                                    Modifier
                                },
                            )
                            .clickable { onPreview(index) },
                    ) {
                        when (cell) {
                            is MediaDraftCell.Local -> {
                                LocalMediaThumb(
                                    uri = cell.uri,
                                    modifier = Modifier.fillMaxSize(),
                                )
                            }
                            is MediaDraftCell.Remote -> {
                                val url = cell.part.previewUrl
                                if (url.isNotBlank()) {
                                    AsyncImage(
                                        model = listMediaImageRequest(context, url, cell.part.assetId),
                                        contentDescription = null,
                                        modifier = Modifier.fillMaxSize(),
                                        contentScale = ContentScale.Crop,
                                    )
                                }
                                if (cell.part.type == MediaType.VIDEO) {
                                    Icon(
                                        Icons.Rounded.PlayCircle,
                                        null,
                                        tint = Color.White,
                                        modifier = Modifier.align(Alignment.Center).size(28.dp),
                                    )
                                }
                            }
                        }
                        if (canRemoveAt(index)) {
                            IconButton(
                                onClick = {
                                    if (latestCells.getOrNull(index)?.key == cell.key && canRemoveAt(index)) {
                                        onRemoveAt(index)
                                    }
                                },
                                modifier = Modifier
                                    .align(Alignment.TopEnd)
                                    .size(28.dp),
                            ) {
                                Icon(
                                    Icons.Rounded.Cancel,
                                    "移除",
                                    tint = Color.White,
                                    modifier = Modifier
                                        .background(Color.Black.copy(alpha = 0.4f), CircleShape)
                                        .padding(2.dp)
                                        .size(16.dp),
                                )
                            }
                        }
                        if (overLimit) {
                            Text(
                                "过大",
                                color = Color.White,
                                style = MaterialTheme.typography.labelSmall,
                                modifier = Modifier
                                    .align(Alignment.Center)
                                    .background(Color(0xCCE25C5C), RoundedCornerShape(6.dp))
                                    .padding(horizontal = 6.dp, vertical = 2.dp),
                            )
                        }
                        if (flash > 0.01f) {
                            Box(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .background(accent.copy(alpha = flash * 0.32f)),
                            )
                        }
                        Text(
                            "${index + 1}",
                            color = Color.White,
                            style = MaterialTheme.typography.labelSmall,
                            modifier = Modifier
                                .align(Alignment.BottomStart)
                                .padding(6.dp)
                                .background(LocalMood.current.soft.copy(alpha = 0.9f), RoundedCornerShape(6.dp))
                                .padding(horizontal = 5.dp, vertical = 1.dp),
                        )
                    }
                }
            }
        }
    }
}
