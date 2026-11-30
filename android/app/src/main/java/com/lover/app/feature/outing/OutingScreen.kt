package com.lover.app.feature.outing

import android.Manifest
import android.content.Context
import android.location.Geocoder
import android.location.LocationManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import coil.compose.AsyncImage
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.lover.app.R
import androidx.core.content.ContextCompat
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lover.app.core.design.LocalMood
import com.lover.app.core.design.LoverDateField
import com.lover.app.core.design.SoftTextField
import com.lover.app.core.media.PickGalleryImageAndVideoMultiple
import com.lover.app.core.media.signedMediaImageRequest
import com.lover.app.core.model.OutingInvite
import com.lover.app.core.model.OutingPlace
import java.util.Locale
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun OutingScreen(
    onClose: () -> Unit,
    viewModel: OutingViewModel = hiltViewModel(),
) {
    val state by viewModel.data.collectAsStateWithLifecycle()
    val places by viewModel.places.collectAsStateWithLifecycle()
    val categories by viewModel.categories.collectAsStateWithLifecycle()
    val visited by viewModel.visited.collectAsStateWithLifecycle()
    val busy by viewModel.busy.collectAsStateWithLifecycle()
    val cityNote by viewModel.cityNote.collectAsStateWithLifecycle()
    val invite = state.currentOuting?.takeIf { it.status == "pending" }
    var drawn by remember { mutableStateOf<String?>(null) }
    var category by remember { mutableStateOf("") }
    var skipVisited by remember { mutableStateOf(false) }
    var radiusKm by remember { mutableStateOf<Int?>(null) }
    var here by remember { mutableStateOf<Pair<Double, Double>?>(null) }
    var recordMemory by remember { mutableStateOf(true) }
    val byCategory = if (category.isBlank()) places else places.filter { it.category == category }
    val byVisited = if (skipVisited) byCategory.filter { it.id !in visited } else byCategory
    val located = byVisited.filter { it.latitude != null && it.longitude != null }
    val pool = when {
        radiusKm == null -> byVisited
        here == null -> emptyList()
        else -> located.filter { place ->
            distanceKm(here!!.first, here!!.second, place.latitude!!, place.longitude!!) <= radiusKm!!
        }
    }
    val filterNote = when {
        invite != null -> null
        category.isNotBlank() && byCategory.isEmpty() -> "这一类还没有地点"
        skipVisited && byVisited.isEmpty() && byCategory.isNotEmpty() -> "去过的都抽过了"
        radiusKm != null && here == null -> "要按距离抽，需要允许定位"
        radiusKm != null && located.isEmpty() && byVisited.isNotEmpty() -> "这些地点还没能定位，暂时不能按距离抽"
        radiusKm != null && pool.isEmpty() -> "这个范围内还没有地点"
        else -> null
    }
    val drawnPlace = pool.firstOrNull { it.id == drawn }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    fun checkCity() {
        scope.launch {
            val city = withContext(Dispatchers.IO) { readCoarseCity(context) }
            viewModel.noteCity(city)
        }
    }
    val permission = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) checkCity() else viewModel.noteCity(null)
    }
    fun readHere() {
        scope.launch {
            here = withContext(Dispatchers.IO) { readFinePoint(context) }
        }
    }
    val finePermission = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) readHere() else here = null
    }
    fun chooseRadius(km: Int?) {
        radiusKm = km
        if (km == null) return
        val granted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == android.content.pm.PackageManager.PERMISSION_GRANTED
        if (granted) readHere() else finePermission.launch(Manifest.permission.ACCESS_FINE_LOCATION)
    }

    LaunchedEffect(Unit) { viewModel.load() }
    LaunchedEffect(pool.map { it.id }, drawn) {
        if (drawn != null && pool.none { it.id == drawn }) drawn = null
    }

    val mood = LocalMood.current
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(mood.background)
            .statusBarsPadding()
            .navigationBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 22.dp, vertical = 8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onClose) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回", tint = mood.accent)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text("去哪玩", style = MaterialTheme.typography.headlineMedium, color = mood.accent.copy(alpha = 0.92f))
                Text("WHERE NEXT", style = MaterialTheme.typography.labelSmall, color = mood.stone)
            }
        }
        Spacer(modifier = Modifier.height(4.dp))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text("南京", style = MaterialTheme.typography.titleLarge, color = mood.accent)
            Spacer(modifier = Modifier.weight(1f))
            Text(
                "使用当前位置",
                modifier = Modifier
                    .clip(RoundedCornerShape(16.dp))
                    .clickable {
                        val granted = ContextCompat.checkSelfPermission(
                            context,
                            Manifest.permission.ACCESS_COARSE_LOCATION,
                        ) == android.content.pm.PackageManager.PERMISSION_GRANTED
                        if (granted) checkCity()
                        else permission.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
                    }
                    .padding(horizontal = 10.dp, vertical = 6.dp),
                style = MaterialTheme.typography.bodyMedium,
                color = mood.soft,
            )
        }
        if (!cityNote.isNullOrBlank()) {
            Text(
                cityNote.orEmpty(),
                modifier = Modifier.padding(start = 12.dp, top = 2.dp),
                color = mood.stone,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        Spacer(modifier = Modifier.height(8.dp))
        if (invite == null) {
            if (categories.isNotEmpty()) {
                CategoryFilters(
                    categories = categories,
                    selected = category,
                    onSelect = { category = it },
                )
                Spacer(modifier = Modifier.height(10.dp))
            }
            FilterChecks(
                skipVisited = skipVisited,
                onSkipVisited = { skipVisited = it },
                radiusKm = radiusKm,
                onRadius = ::chooseRadius,
            )
            if (!filterNote.isNullOrBlank()) {
                Text(
                    filterNote,
                    modifier = Modifier.padding(start = 4.dp, top = 8.dp),
                    color = mood.stone,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            Spacer(modifier = Modifier.height(14.dp))
        }
        when {
            invite == null -> DrawStage(
                place = drawnPlace,
                distance = distanceLabel(here, drawnPlace),
                busy = busy,
                enabled = pool.isNotEmpty() && !busy,
                recordMemory = recordMemory,
                onRecordMemory = { recordMemory = it },
                onDraw = {
                    drawn = pickPlace(pool, drawn)?.id
                },
                onInvite = {
                    val id = drawnPlace?.id ?: return@DrawStage
                    viewModel.invite(id, recordMemory)
                },
            )
            invite.role == "recipient" -> RespondStage(
                invite = invite,
                busy = busy,
                onAccept = { viewModel.accept(invite.id) },
                onDecline = { viewModel.decline(invite.id) },
            )
            else -> WaitingStage(
                invite = invite,
                busy = busy,
                onCancel = { viewModel.cancel(invite.id) },
            )
        }
    }
}

@Composable
fun OutingMemoryScreen(
    inviteId: String,
    mediaId: String,
    placeName: String,
    area: String,
    address: String = "",
    initialDate: String,
    initialCaption: String,
    onClose: () -> Unit,
    viewModel: OutingViewModel = hiltViewModel(),
) {
    val busy by viewModel.busy.collectAsStateWithLifecycle()
    var date by rememberSaveable(initialDate) { mutableStateOf(initialDate) }
    var caption by rememberSaveable(initialCaption) { mutableStateOf(initialCaption) }
    var partIds by remember { mutableStateOf(listOf<String>()) }
    var newUris by remember { mutableStateOf(listOf<String>()) }
    val mood = LocalMood.current
    val pick = rememberLauncherForActivityResult(PickGalleryImageAndVideoMultiple()) { uris ->
        if (uris.isNotEmpty()) newUris = (newUris + uris.map { it.toString() }).distinct()
    }

    LaunchedEffect(mediaId) {
        viewModel.loadMedia(mediaId) { item ->
            partIds = item.assets.map { it.id }
            if (caption.isBlank()) caption = item.caption
            if (item.mediaDate.isNotBlank()) date = item.mediaDate
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(mood.background)
            .statusBarsPadding()
            .navigationBarsPadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 22.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onClose) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回", tint = mood.accent)
            }
            Column {
                Text("待完成 · 邀约", style = MaterialTheme.typography.labelSmall, color = mood.soft)
                Text(placeName, style = MaterialTheme.typography.headlineMedium, color = mood.accent)
            }
        }
        if (area.isNotBlank()) {
            Text(area, color = mood.stone, style = MaterialTheme.typography.bodySmall)
        }
        if (address.isNotBlank()) {
            Text(address, color = mood.stone, style = MaterialTheme.typography.bodySmall)
        }
        LoverDateField(value = date, onValueChange = { date = it }, label = "日期")
        SoftTextField(
            value = caption,
            onValueChange = { caption = it },
            label = "这一次",
            placeholder = "想补一句就写在这里",
        )
        Text(
            "已有 ${partIds.size} 张，新选 ${newUris.size} 张",
            color = mood.stone,
            style = MaterialTheme.typography.bodySmall,
        )
        TextButton(onClick = { pick.launch(Unit) }, enabled = !busy) {
            Icon(Icons.Rounded.Add, contentDescription = null, tint = mood.soft)
            Text("添加照片或视频", color = mood.soft)
        }
        Button(
            onClick = {
                viewModel.saveAndComplete(
                    inviteId = inviteId,
                    mediaId = mediaId,
                    caption = caption,
                    date = date,
                    existingPartIds = partIds,
                    newUris = newUris.map(Uri::parse),
                    onDone = onClose,
                )
            },
            enabled = !busy && (partIds.isNotEmpty() || newUris.isNotEmpty()),
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(28.dp),
            colors = ButtonDefaults.buttonColors(containerColor = mood.soft, contentColor = Color.White),
        ) { Text("完成这次时光") }
        TextButton(
            onClick = { viewModel.abandon(inviteId, onClose) },
            enabled = !busy,
            modifier = Modifier.align(Alignment.CenterHorizontally),
        ) { Text("取消这次邀约", color = mood.stone) }
    }
}

@Composable
private fun DrawStage(
    place: OutingPlace?,
    distance: String?,
    busy: Boolean,
    enabled: Boolean,
    recordMemory: Boolean,
    onRecordMemory: (Boolean) -> Unit,
    onDraw: () -> Unit,
    onInvite: () -> Unit,
) {
    val mood = LocalMood.current
    PlaceCard(place = place, idle = "今天去哪儿", distance = distance)
    Spacer(modifier = Modifier.height(18.dp))
    if (place == null) {
        RoseButton("去哪玩", enabled = enabled, onClick = onDraw)
    } else {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Checkbox(
                checked = recordMemory,
                onCheckedChange = onRecordMemory,
                colors = CheckboxDefaults.colors(
                    checkedColor = mood.soft,
                    uncheckedColor = mood.stone.copy(alpha = 0.45f),
                    checkmarkColor = Color.White,
                ),
            )
            Text(
                "对方同意后，记一条待完成的时光",
                color = mood.stone,
                style = MaterialTheme.typography.bodySmall,
            )
        }
        RoseButton("邀请 TA", enabled = !busy, onClick = onInvite)
        TextButton(onClick = onDraw, enabled = !busy, modifier = Modifier.fillMaxWidth()) {
            Text("换一个", color = mood.stone)
        }
    }
}

@Composable
private fun WaitingStage(invite: OutingInvite, busy: Boolean, onCancel: () -> Unit) {
    PlaceCard(place = invite.place, idle = "")
    Spacer(modifier = Modifier.height(16.dp))
    Text(
        "已邀请，等 TA 回应",
        modifier = Modifier.fillMaxWidth(),
        textAlign = TextAlign.Center,
        color = LocalMood.current.stone,
    )
    TextButton(onClick = onCancel, enabled = !busy, modifier = Modifier.fillMaxWidth()) {
        Text("取消邀请", color = LocalMood.current.stone)
    }
}

@Composable
private fun RespondStage(
    invite: OutingInvite,
    busy: Boolean,
    onAccept: () -> Unit,
    onDecline: () -> Unit,
) {
    PlaceCard(place = invite.place, idle = "")
    Spacer(modifier = Modifier.height(12.dp))
    Text(
        "你的另一半随机了一个地方，我们一起去 ${invite.place.name} 玩呀",
        color = LocalMood.current.accent,
        style = MaterialTheme.typography.bodyLarge,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth(),
    )
    Spacer(modifier = Modifier.height(16.dp))
    RoseButton("没问题", enabled = !busy, onClick = onAccept)
    TextButton(onClick = onDecline, enabled = !busy, modifier = Modifier.fillMaxWidth()) {
        Text("下次再说", color = LocalMood.current.stone)
    }
}

@Composable
private fun PlaceCard(place: OutingPlace?, idle: String, distance: String? = null) {
    AnimatedContent(
        targetState = place?.id ?: "idle",
        transitionSpec = {
            (fadeIn(androidx.compose.animation.core.tween(700)) + scaleIn(initialScale = 0.96f)) togetherWith
                fadeOut(androidx.compose.animation.core.tween(220))
        },
        label = "place",
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(280.dp)
                .clip(RoundedCornerShape(34.dp)),
            contentAlignment = Alignment.Center,
        ) {
            val remote = place?.imageUrl?.takeIf { it.isNotBlank() }
            if (remote != null) {
                AsyncImage(
                    model = signedMediaImageRequest(LocalContext.current, remote),
                    contentDescription = null,
                    modifier = Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop,
                )
            } else {
                Image(
                    painter = painterResource(outingBackdrop()),
                    contentDescription = null,
                    modifier = Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop,
                )
            }
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            listOf(
                                Color.Black.copy(alpha = 0.12f),
                                Color(0xFF4A2A32).copy(alpha = 0.46f),
                            ),
                        ),
                    ),
            )
            if (place == null) {
                Text(idle, style = MaterialTheme.typography.headlineMedium, color = Color.White)
            } else {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.padding(28.dp),
                ) {
                    if (place.category.isNotBlank()) {
                        Text(
                            place.category,
                            color = Color.White.copy(alpha = 0.78f),
                            style = MaterialTheme.typography.labelSmall,
                        )
                        Spacer(modifier = Modifier.height(8.dp))
                    }
                    Text(place.name, style = MaterialTheme.typography.headlineMedium, color = Color.White, textAlign = TextAlign.Center)
                    Spacer(modifier = Modifier.height(10.dp))
                    Text(place.blurb, color = Color.White.copy(alpha = 0.92f), textAlign = TextAlign.Center, style = MaterialTheme.typography.bodyLarge)
                    Spacer(modifier = Modifier.height(8.dp))
                    Text(place.area, color = Color.White.copy(alpha = 0.78f), style = MaterialTheme.typography.labelSmall)
                    if (place.address.isNotBlank()) {
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(
                            place.address,
                            color = Color.White.copy(alpha = 0.72f),
                            style = MaterialTheme.typography.labelSmall,
                            textAlign = TextAlign.Center,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    if (!distance.isNullOrBlank()) {
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(distance, color = Color.White.copy(alpha = 0.86f), style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }
    }
}

@Composable
private fun RoseButton(text: String, enabled: Boolean, onClick: () -> Unit) {
    val mood = LocalMood.current
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(28.dp),
        colors = ButtonDefaults.buttonColors(containerColor = mood.soft, contentColor = Color.White),
    ) { Text(text) }
}

@Composable
internal fun OutingHomeBanner(
    placeName: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val mood = LocalMood.current
    Text(
        "你的另一半随机了一个地方，我们一起去 $placeName 玩呀",
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(28.dp))
            .background(mood.blush)
            .clickable(onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 16.dp),
        style = MaterialTheme.typography.titleMedium,
        color = mood.accent,
    )
}

private fun outingBackdrop(): Int = R.drawable.outing_idle

@Composable
internal fun OutingEntryBall(
    showDot: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val mood = LocalMood.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val statusTop = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val navBottom = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
    BoxWithConstraints(modifier) {
        val ball = 56.dp
        val edge = 16.dp
        val minX = edge
        val maxX = (maxWidth - ball - edge).coerceAtLeast(minX)
        val minY = statusTop + 8.dp
        val maxY = (maxHeight - ball - navBottom - 108.dp).coerceAtLeast(minY)
        var anchorRight by rememberSaveable { mutableStateOf(true) }
        var yFraction by rememberSaveable { mutableFloatStateOf(1f) }
        val restX = remember { Animatable(0f) }
        val restY = remember { Animatable(0f) }
        var placed by remember { mutableStateOf(false) }
        var dragging by remember { mutableStateOf(false) }
        var dragX by remember { mutableFloatStateOf(0f) }
        var dragY by remember { mutableFloatStateOf(0f) }
        val scale by animateFloatAsState(if (dragging) 1.12f else 1f, label = "ball-scale")
        val shownX = if (dragging) dragX else restX.value
        val shownY = if (dragging) dragY else restY.value
        val openPage by rememberUpdatedState(onClick)

        LaunchedEffect(maxWidth, maxHeight) {
            if (dragging) return@LaunchedEffect
            val targetX = with(density) { (if (anchorRight) maxX else minX).toPx() }
            val span = (maxY - minY).coerceAtLeast(0.dp)
            val targetY = with(density) { (minY + span * yFraction.coerceIn(0f, 1f)).toPx() }
            if (!placed) {
                restX.snapTo(targetX)
                restY.snapTo(targetY)
                placed = true
            } else {
                restX.animateTo(targetX, spring(Spring.DampingRatioMediumBouncy, Spring.StiffnessMedium))
                restY.animateTo(targetY, spring(Spring.DampingRatioNoBouncy, Spring.StiffnessMedium))
            }
        }

        if (!placed) return@BoxWithConstraints
        Box(
            modifier = Modifier
                .offset { IntOffset(shownX.roundToInt(), shownY.roundToInt()) }
                .size(ball)
                .graphicsLayer {
                    scaleX = scale
                    scaleY = scale
                    rotationZ = if (dragging) ((dragX - restX.value) / 28f).coerceIn(-8f, 8f) else 0f
                }
                .shadow(if (dragging) 16.dp else 6.dp, CircleShape)
                .clip(CircleShape)
                .background(mood.soft)
                .pointerInput(Unit) {
                    detectTapGestures(onTap = { openPage() })
                }
                .pointerInput(maxWidth, maxHeight) {
                    detectDragGestures(
                        onDragStart = {
                            dragging = true
                            dragX = restX.value
                            dragY = restY.value
                        },
                        onDrag = { change, drag ->
                            change.consume()
                            dragX = (dragX + drag.x).coerceIn(minX.toPx(), maxX.toPx())
                            dragY = (dragY + drag.y).coerceIn(minY.toPx(), maxY.toPx())
                        },
                        onDragEnd = {
                            val minXp = minX.toPx()
                            val maxXp = maxX.toPx()
                            val minYp = minY.toPx()
                            val maxYp = maxY.toPx()
                            anchorRight = dragX >= (minXp + maxXp) / 2f
                            val span = (maxYp - minYp).coerceAtLeast(1f)
                            yFraction = ((dragY - minYp) / span).coerceIn(0f, 1f)
                            val targetX = if (anchorRight) maxXp else minXp
                            scope.launch {
                                restX.snapTo(dragX)
                                restY.snapTo(dragY)
                                dragging = false
                                restX.animateTo(
                                    targetX,
                                    spring(Spring.DampingRatioMediumBouncy, Spring.StiffnessMediumLow),
                                )
                            }
                        },
                        onDragCancel = {
                            dragging = false
                        },
                    )
                },
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Rounded.Place, contentDescription = "去哪玩", tint = Color.White)
            if (showDot) {
                Box(
                    Modifier
                        .align(Alignment.TopEnd)
                        .padding(top = 6.dp, end = 6.dp)
                        .size(8.dp)
                        .background(Color(0xFFE53935), CircleShape),
                )
            }
        }
    }
}

@Composable
private fun CategoryFilters(
    categories: List<String>,
    selected: String,
    onSelect: (String) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        CategoryChip("全部", selected.isBlank()) { onSelect("") }
        categories.forEach { item ->
            CategoryChip(item, selected == item) { onSelect(item) }
        }
    }
}

@Composable
private fun FilterChecks(
    skipVisited: Boolean,
    onSkipVisited: (Boolean) -> Unit,
    radiusKm: Int?,
    onRadius: (Int?) -> Unit,
) {
    val mood = LocalMood.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        Checkbox(
            checked = skipVisited,
            onCheckedChange = onSkipVisited,
            colors = CheckboxDefaults.colors(
                checkedColor = mood.soft,
                uncheckedColor = mood.stone.copy(alpha = 0.45f),
                checkmarkColor = Color.White,
            ),
        )
        Text("不去已经去过的", color = mood.stone, style = MaterialTheme.typography.bodySmall)
    }
    Spacer(modifier = Modifier.height(4.dp))
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        listOf(null to "不限", 1 to "1 公里", 3 to "3 公里", 5 to "5 公里", 10 to "10 公里").forEach { (km, label) ->
            CategoryChip(label, radiusKm == km) { onRadius(km) }
        }
    }
}

@Composable
private fun CategoryChip(label: String, selected: Boolean, onClick: () -> Unit) {
    val mood = LocalMood.current
    Text(
        label,
        modifier = Modifier
            .clip(RoundedCornerShape(18.dp))
            .background(if (selected) mood.soft else mood.blush)
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 8.dp),
        color = if (selected) Color.White else mood.stone,
        style = MaterialTheme.typography.bodySmall,
    )
}

private fun distanceLabel(here: Pair<Double, Double>?, place: OutingPlace?): String? {
    val point = here ?: return null
    val latitude = place?.latitude ?: return null
    val longitude = place.longitude ?: return null
    val km = distanceKm(point.first, point.second, latitude, longitude)
    val text = if (km < 10) String.format(Locale.CHINA, "%.1f", km) else String.format(Locale.CHINA, "%.0f", km)
    return "约 $text 公里"
}

private fun distanceKm(fromLatitude: Double, fromLongitude: Double, toLatitude: Double, toLongitude: Double): Double {
    val earth = 6371.0
    val dLat = Math.toRadians(toLatitude - fromLatitude)
    val dLng = Math.toRadians(toLongitude - fromLongitude)
    val a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
        Math.cos(Math.toRadians(fromLatitude)) * Math.cos(Math.toRadians(toLatitude)) *
        Math.sin(dLng / 2) * Math.sin(dLng / 2)
    return earth * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
}

@android.annotation.SuppressLint("MissingPermission")
private fun readFinePoint(context: Context): Pair<Double, Double>? {
    val manager = context.getSystemService(LocationManager::class.java) ?: return null
    val location = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
        .firstNotNullOfOrNull { provider ->
            runCatching {
                if (manager.isProviderEnabled(provider)) manager.getLastKnownLocation(provider) else null
            }.getOrNull()
        } ?: return null
    return location.latitude to location.longitude
}

private fun pickPlace(places: List<OutingPlace>, excludeId: String?): OutingPlace? {
    val pool = places.filter { it.id != excludeId }.ifEmpty { places }
    return pool.randomOrNull()
}

private fun readCoarseCity(context: Context): String? {
    val manager = context.getSystemService(LocationManager::class.java) ?: return null
    val location = listOf(LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER)
        .firstNotNullOfOrNull { provider ->
            runCatching {
                if (manager.isProviderEnabled(provider)) manager.getLastKnownLocation(provider) else null
            }.getOrNull()
        } ?: return null
    return runCatching {
        Geocoder(context, Locale.CHINA)
            .getFromLocation(location.latitude, location.longitude, 1)
            ?.firstOrNull()
            ?.let { it.locality ?: it.subAdminArea ?: it.adminArea }
    }.getOrNull()
}
