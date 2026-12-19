package com.lover.app.feature.outing

import android.Manifest
import android.icu.text.Transliterator
import android.content.Context
import android.location.Address
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.Looper
import android.util.Log
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.basicMarquee
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AddPhotoAlternate
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import coil.compose.AsyncImage
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.lover.app.BuildConfig
import com.lover.app.R
import androidx.core.content.ContextCompat
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lover.app.core.design.LocalMood
import com.lover.app.core.design.LoverDateField
import com.lover.app.core.design.LoverLogoPhoto
import com.lover.app.core.design.LoverTimeField
import com.lover.app.core.design.SoftTextField
import com.lover.app.core.data.AppRepository
import com.lover.app.core.media.mediaResult
import com.lover.app.core.media.signedMediaImageRequest
import com.lover.app.core.model.OutingCompleteResult
import com.lover.app.core.model.OutingHistoryItem
import com.lover.app.core.model.OutingInvite
import com.lover.app.core.model.OutingPlace
import com.lover.app.core.model.PendingOutingMemory
import com.lover.app.feature.main.ComposerMaxMediaPick
import com.lover.app.feature.main.mediaPreviewAssets
import com.lover.app.feature.main.rememberMediaCellPicker
import com.lover.app.feature.main.ComposerScaffold
import com.lover.app.feature.main.MediaDraftCell
import com.lover.app.feature.main.MediaPreviewDialog
import com.lover.app.feature.main.ReorderableMediaDraftGrid
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.coroutines.resume
import kotlin.math.roundToInt
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

@Composable
fun OutingScreen(
    onClose: () -> Unit,
    onOpenMemory: (String) -> Unit = {},
    onOpenMakeUp: (PendingOutingMemory) -> Unit = {},
    viewModel: OutingViewModel = hiltViewModel(),
) {
    val state by viewModel.data.collectAsStateWithLifecycle()
    val places by viewModel.places.collectAsStateWithLifecycle()
    val loadedCities by viewModel.cities.collectAsStateWithLifecycle()
    val categories by viewModel.categories.collectAsStateWithLifecycle()
    val visited by viewModel.visited.collectAsStateWithLifecycle()
    val favorites by viewModel.favorites.collectAsStateWithLifecycle()
    val busy by viewModel.busy.collectAsStateWithLifecycle()
    val myPending = state.pendingOutings.filter { it.role == "initiator" }
    val theirPending = state.pendingOutings.filter { it.role == "recipient" }
    var drawn by remember { mutableStateOf<String?>(null) }
    var seen by remember { mutableStateOf(setOf<String>()) }
    var category by remember { mutableStateOf("") }
    var skipVisited by remember { mutableStateOf(false) }
    var fromFavorites by remember { mutableStateOf(false) }
    var showSkipHint by remember { mutableStateOf(false) }
    var radiusKm by remember { mutableStateOf<Int?>(null) }
    var here by remember { mutableStateOf<Pair<Double, Double>?>(null) }
    var recordMemory by remember { mutableStateOf(true) }
    var showCategory by remember { mutableStateOf(false) }
    var showDistance by remember { mutableStateOf(false) }
    var showCity by remember { mutableStateOf(false) }
    var city by rememberSaveable { mutableStateOf("南京") }
    val initialMeet = remember { nextShanghaiHour() }
    var meetDate by remember { mutableStateOf(initialMeet.toLocalDate().toString()) }
    var meetTime by remember {
        mutableStateOf("%02d:%02d".format(initialMeet.hour, initialMeet.minute))
    }
    val cityChoices = loadedCities.ifEmpty { places.map { it.city }.filter { it.isNotBlank() }.distinct() }
    val inCity = places.filter { it.city == city }
    val byCategory = if (category.isBlank()) inCity else inCity.filter { it.category == category }
    val cityFavorites = inCity.filter { it.id in favorites }
    val canPickFavorites = cityFavorites.size >= 2
    val pickingFavorites = fromFavorites && canPickFavorites
    val byFavorite = if (pickingFavorites) byCategory.filter { it.id in favorites } else byCategory
    val byVisited = if (skipVisited) byFavorite.filter { it.id !in visited } else byFavorite
    val located = byVisited.filter { it.latitude != null && it.longitude != null }
    val pool = when {
        radiusKm == null -> byVisited
        here == null -> emptyList()
        else -> located.filter { place ->
            distanceKm(here!!.first, here!!.second, place.latitude!!, place.longitude!!) <= radiusKm!!
        }
    }
    val filterNote = when {
        pickingFavorites && cityFavorites.isEmpty() -> "这座城市还没有我们喜欢的地址"
        category.isNotBlank() && byCategory.isEmpty() -> "这一类还没有地点"
        pickingFavorites && byFavorite.isEmpty() && byCategory.isNotEmpty() -> "这一类还没有我们喜欢的地址"
        skipVisited && byVisited.isEmpty() && byFavorite.isNotEmpty() -> "去过的都抽过了"
        radiusKm != null && here == null -> "要按距离抽，需要允许定位"
        radiusKm != null && located.isEmpty() && byVisited.isNotEmpty() -> "这些地点还没能定位，暂时不能按距离抽"
        radiusKm != null && pool.isEmpty() -> if (pickingFavorites) "这个范围内还没有我们喜欢的地址" else "这个范围内还没有地点"
        else -> null
    }
    val drawnPlace = pool.firstOrNull { it.id == drawn } ?: places.firstOrNull { it.id == drawn }
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var hereDetail by remember { mutableStateOf("") }
    fun checkCity() {
        scope.launch {
            hereLog("开始读取当前位置")
            val reading = mediaResult {
                withContext(Dispatchers.IO) { preciseLocation(context) }
            }.getOrDefault(HereReading(null, false))
            val location = reading.location
            if (location == null) {
                hereDetail = ""
                val notice = if (reading.coarse) HERE_COARSE else HERE_MISSING
                hereLog(notice)
                viewModel.info(notice)
                return@launch
            }
            val ageSeconds = ((System.currentTimeMillis() - location.time) / 1000).coerceAtLeast(0)
            hereLog(
                "定位点 provider=${location.provider} accuracy=${location.accuracy}米 age=${ageSeconds}秒 " +
                    "lat=${"%.4f".format(location.latitude)} lng=${"%.4f".format(location.longitude)}",
            )
            var described = mediaResult {
                viewModel.describeHere(location.latitude, location.longitude)
            }.onFailure { error ->
                hereLog("地址接口失败 ${error.message ?: error.javaClass.simpleName}")
            }.getOrNull()
            if (described != null) {
                hereLog("地址接口 city=${described.city} detail=${described.detail}")
            }
            if (described == null || (described.city.isBlank() && described.detail.isBlank())) {
                described = localHereAddress(context, location)
                if (described != null) {
                    hereLog("本地地址 city=${described.city} detail=${described.detail}")
                }
            }
            here = location.latitude to location.longitude
            hereDetail = described?.detail.orEmpty()
            val locatedCity = described?.city.orEmpty()
            val matched = matchOutingCity(locatedCity, cityChoices)
            if (matched != null) city = matched
            else if (locatedCity.isNotBlank()) {
                viewModel.info("${bareCityName(locatedCity)}还没有可去的地点")
            } else if (described == null || described.detail.isBlank()) {
                hereLog("街道为空，界面不显示")
                viewModel.info(HERE_ADDRESS)
            }
        }
    }
    val addressPermission = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { granted ->
        if (granted[Manifest.permission.ACCESS_FINE_LOCATION] == true) checkCity() else {
            hereDetail = ""
            hereLog("精确定位权限被拒绝")
            viewModel.info(HERE_PERMISSION)
        }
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
    LaunchedEffect(cityChoices) {
        if (cityChoices.isNotEmpty() && city !in cityChoices) city = cityChoices.first()
    }
    LaunchedEffect(canPickFavorites) {
        if (!canPickFavorites) fromFavorites = false
    }
    LaunchedEffect(pool.map { it.id }, drawn) {
        if (drawn != null && pool.none { it.id == drawn }) drawn = null
    }

    val mood = LocalMood.current
    val upcoming = state.pendingOutingMemories.sortedBy { planSortKey(it) }
    val outingMe = state.user
    val outingPartner = state.couple?.members?.firstOrNull { it.id != outingMe?.id }
    var composing by rememberSaveable { mutableStateOf(false) }
    val showDraw = (upcoming.isEmpty() && myPending.isEmpty() && theirPending.isEmpty()) || composing
    var showHistory by remember { mutableStateOf(false) }
    var showFavorites by remember { mutableStateOf(false) }
    var completeTarget by remember { mutableStateOf<PendingOutingMemory?>(null) }
    if (showHistory) {
        OutingHistoryScreen(
            onClose = { showHistory = false },
            viewModel = viewModel,
            onOpenMemory = onOpenMemory,
            onOpenMakeUp = onOpenMakeUp,
            onMakeUp = { placeId ->
                // 补遗憾：回主页面展开新建面板并预选该地址，可直接邀请 TA
                showHistory = false
                composing = true
                drawn = placeId
            },
        )
        return
    }
    if (showFavorites) {
        FavoritePlacesScreen(
            onClose = { showFavorites = false },
            viewModel = viewModel,
            onAgain = { placeId ->
                // 再去一次：回主页面展开新建面板并预选该地址，可直接邀请 TA
                showFavorites = false
                composing = true
                drawn = placeId
            },
        )
        return
    }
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
            PageEntry("喜欢", onClick = { showFavorites = true })
            Spacer(modifier = Modifier.width(8.dp))
            PageEntry("记录", onClick = { showHistory = true })
        }
        Spacer(modifier = Modifier.height(4.dp))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 12.dp),
            verticalAlignment = Alignment.Bottom,
        ) {
            Row(
                modifier = Modifier
                    .alignByBaseline()
                    .clip(RoundedCornerShape(12.dp))
                    .clickable(enabled = cityChoices.isNotEmpty()) { showCity = true },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    city,
                    style = MaterialTheme.typography.titleLarge,
                    color = mood.accent,
                )
                Icon(
                    Icons.Rounded.KeyboardArrowDown,
                    contentDescription = "选择城市",
                    tint = mood.soft,
                    modifier = Modifier
                        .padding(start = 2.dp)
                        .size(22.dp),
                )
            }
            if (hereDetail.isNotBlank()) {
                Text(
                    hereDetail,
                    modifier = Modifier
                        .alignByBaseline()
                        .padding(start = 6.dp)
                        .weight(1f)
                        .basicMarquee(iterations = Int.MAX_VALUE, initialDelayMillis = 600),
                    color = mood.stone,
                    fontSize = 10.sp,
                    maxLines = 1,
                    softWrap = false,
                )
            } else {
                Spacer(modifier = Modifier.weight(1f))
            }
            Text(
                "使用当前位置",
                modifier = Modifier
                    .clip(RoundedCornerShape(16.dp))
                    .clickable {
                        val granted = ContextCompat.checkSelfPermission(
                            context,
                            Manifest.permission.ACCESS_FINE_LOCATION,
                        ) == android.content.pm.PackageManager.PERMISSION_GRANTED
                        if (granted) checkCity()
                        else {
                            hereLog("还没有精确定位权限，正在申请")
                            addressPermission.launch(
                                arrayOf(
                                    Manifest.permission.ACCESS_FINE_LOCATION,
                                    Manifest.permission.ACCESS_COARSE_LOCATION,
                                ),
                            )
                        }
                    }
                    .padding(horizontal = 10.dp, vertical = 6.dp),
                style = MaterialTheme.typography.bodyMedium,
                color = mood.soft,
            )
        }
        Spacer(modifier = Modifier.height(12.dp))
        if (theirPending.isNotEmpty() || myPending.isNotEmpty() || upcoming.isNotEmpty()) {
            PlanAction(text = if (composing) "收起" else "新建要约", onClick = { composing = !composing })
            Spacer(modifier = Modifier.height(16.dp))
        }
        if (showDraw) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                ChoiceField(
                    label = "类型",
                    value = category.ifBlank { "全部" },
                    modifier = Modifier.weight(1f),
                    onClick = { showCategory = true },
                )
                ChoiceField(
                    label = "距离",
                    value = radiusKm?.let { "$it 公里" } ?: "不限",
                    modifier = Modifier.weight(1f),
                    onClick = { showDistance = true },
                )
            }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (canPickFavorites) {
                    FilterChoice(
                        label = "从我们喜欢的地址中挑选",
                        checked = fromFavorites,
                        onClick = { fromFavorites = !fromFavorites },
                    )
                }
                FilterChoice(
                    label = "去个陌生的地方约会",
                    checked = skipVisited,
                    onClick = {
                        skipVisited = !skipVisited
                        if (skipVisited) showSkipHint = true
                    },
                )
            }
            if (!filterNote.isNullOrBlank()) {
                Text(
                    filterNote,
                    modifier = Modifier.padding(start = 4.dp, top = 8.dp),
                    color = mood.stone,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            Spacer(modifier = Modifier.height(20.dp))
        }
        if (showCity && cityChoices.isNotEmpty()) {
            CityChoiceSheet(
                cities = cityChoices,
                selected = city,
                onPick = { label ->
                    if (label != city) hereDetail = ""
                    city = label
                    showCity = false
                },
                onDismiss = { showCity = false },
            )
        }
        if (showCategory) {
            ChoiceSheet(
                title = "类型",
                labels = listOf("全部") + categories,
                selected = category.ifBlank { "全部" },
                onPick = { label ->
                    category = if (label == "全部") "" else label
                    showCategory = false
                },
                onDismiss = { showCategory = false },
            )
        }
        if (showSkipHint) {
            AlertDialog(
                onDismissRequest = { showSkipHint = false },
                shape = RoundedCornerShape(28.dp),
                containerColor = mood.background,
                title = { Text("去个陌生的地方约会") },
                text = { Text("选中后，会排除已接收过邀请的地方") },
                confirmButton = {
                    TextButton(onClick = { showSkipHint = false }) {
                        Text("知道了", color = mood.soft)
                    }
                },
            )
        }
        if (showDistance) {
            val distanceLabels = listOf("不限", "1 公里", "3 公里", "5 公里", "10 公里")
            ChoiceSheet(
                title = "距离",
                labels = distanceLabels,
                selected = radiusKm?.let { "$it 公里" } ?: "不限",
                onPick = { label ->
                    val km = when (label) {
                        "1 公里" -> 1
                        "3 公里" -> 3
                        "5 公里" -> 5
                        "10 公里" -> 10
                        else -> null
                    }
                    chooseRadius(km)
                    showDistance = false
                },
                onDismiss = { showDistance = false },
            )
        }
        when {
            showDraw -> DrawStage(
                place = drawnPlace,
                distance = distanceLabel(here, drawnPlace),
                busy = busy,
                enabled = pool.isNotEmpty() && !busy,
                recordMemory = recordMemory,
                onRecordMemory = { recordMemory = it },
                meetDate = meetDate,
                meetTime = meetTime,
                onMeetDate = { meetDate = it },
                onMeetTime = { meetTime = it },
                onDraw = {
                    val pick = pickPlace(pool, seen)
                    drawn = pick?.place?.id
                    seen = pick?.seen ?: seen
                },
                onInvite = {
                    val id = drawnPlace?.id ?: return@DrawStage
                    viewModel.invite(id, recordMemory, meetAtIso(meetDate, meetTime)) {
                        // 邀约发出后收起新建面板，回到列表看新发出的卡
                        composing = false
                        drawn = null
                    }
                },
            )
        }
        if (theirPending.isNotEmpty() || myPending.isNotEmpty() || upcoming.isNotEmpty()) {
            Spacer(modifier = Modifier.height(16.dp))
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                theirPending.forEach { pending ->
                    OutingInviteCard(
                        invite = pending,
                        inviterNickname = outingPartner?.nickname ?: "TA",
                        inviterAvatarUrl = outingPartner?.avatarUrl,
                        busy = busy,
                        onAccept = { viewModel.accept(pending.id) },
                        onDecline = { viewModel.decline(pending.id) },
                        onCancel = {},
                        onOpen = {},
                    )
                }
                myPending.forEach { pending ->
                    OutingInviteCard(
                        invite = pending,
                        inviterNickname = outingMe?.nickname ?: "TA",
                        inviterAvatarUrl = outingMe?.avatarUrl,
                        busy = busy,
                        onAccept = {},
                        onDecline = {},
                        onCancel = { viewModel.cancel(pending.id) },
                        onOpen = {},
                    )
                }
                upcoming.forEach { memory ->
                    AgreedPlanCard(
                        place = planPlace(memory, places),
                        whenText = planWhen(memory),
                        meNickname = outingMe?.nickname ?: "",
                        meAvatarUrl = outingMe?.avatarUrl,
                        partnerNickname = outingPartner?.nickname ?: "",
                        partnerAvatarUrl = outingPartner?.avatarUrl,
                        canComplete = memory.mediaItemId.isBlank(),
                        busy = busy,
                        onComplete = { completeTarget = memory },
                    )
                }
            }
        }
        val completeItem = completeTarget
        if (completeItem != null) {
            AlertDialog(
                onDismissRequest = { completeTarget = null },
                shape = RoundedCornerShape(28.dp),
                containerColor = mood.background,
                title = { Text("完成这次约定", color = mood.accent) },
                text = {
                    Text(
                        "「${completeItem.placeName}」标记完成后会从待完成里收起，双方都不再看到这条待办。",
                        color = mood.stone,
                    )
                },
                confirmButton = {
                    TextButton(onClick = {
                        completeTarget = null
                        viewModel.completePlan(completeItem.id)
                    }) { Text("完成", color = mood.soft) }
                },
                dismissButton = {
                    TextButton(onClick = { completeTarget = null }) { Text("再想想", color = mood.stone) }
                },
            )
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OutingMemoryScreen(
    inviteId: String,
    mediaId: String,
    placeName: String,
    area: String,
    address: String = "",
    placeImageUrl: String? = null,
    initialDate: String,
    initialCaption: String,
    onClose: () -> Unit,
    viewModel: OutingViewModel = hiltViewModel(),
) = key(inviteId, mediaId, viewModel) {
    OutingMemoryContent(
        inviteId, mediaId, placeName, area, address, placeImageUrl, initialDate, initialCaption, onClose, viewModel,
    )
}

@Composable
private fun OutingMemoryContent(
    inviteId: String,
    mediaId: String,
    placeName: String,
    area: String,
    address: String,
    placeImageUrl: String?,
    initialDate: String,
    initialCaption: String,
    onClose: () -> Unit,
    viewModel: OutingViewModel,
) {
    val busy by viewModel.busy.collectAsStateWithLifecycle()
    val epoch = remember { viewModel.data.value.sessionEpoch }
    var date by rememberSaveable { mutableStateOf(initialDate) }
    var caption by rememberSaveable { mutableStateOf(initialCaption) }
    var textEdited by rememberSaveable { mutableStateOf(false) }
    var dateEdited by rememberSaveable { mutableStateOf(false) }
    var ready by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableStateOf(0) }
    var closed by remember { mutableStateOf(false) }
    var cells by remember { mutableStateOf<List<MediaDraftCell>>(emptyList()) }
    var previewIndex by remember { mutableStateOf<Int?>(null) }
    var confirmDeleteDraft by remember { mutableStateOf(false) }
    var offer by remember { mutableStateOf<OutingCompleteResult?>(null) }
    val mood = LocalMood.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val remaining = (ComposerMaxMediaPick - cells.size).coerceAtLeast(0)

    fun current() = !closed && scope.isActive && epoch == viewModel.data.value.sessionEpoch
    fun close() {
        if (current()) {
            closed = true
            onClose()
        }
    }
    BackHandler { close() }

    LaunchedEffect(attempt) {
        val ticket = attempt
        failed = false
        val result = mediaResult { viewModel.loadMedia(mediaId) }
        if (!current() || ticket != attempt) return@LaunchedEffect
        result.onSuccess { item ->
            cells = item.assets.sortedBy { it.sortOrder }.map { MediaDraftCell.Remote(it) }
            if (!textEdited) caption = item.caption.ifBlank { initialCaption }
            if (!dateEdited) date = item.mediaDate.ifBlank { initialDate }
            ready = true
        }.onFailure { failed = true }
    }
    if (!ready) {
        ComposerScaffold(
            title = "补记这次时光",
            subtitle = if (failed) "详情加载失败" else "正在读取时光详情…",
            onClose = ::close,
            actionEnabled = failed,
            actionLabel = if (failed) "重试" else "加载中…",
            onAction = { if (failed && current()) attempt++ },
            showTopAction = false,
        ) { padding ->
            if (failed) {
                Text(
                    "暂时无法读取原有照片和文字，请重试后再编辑。",
                    modifier = Modifier.padding(padding).padding(20.dp),
                    color = mood.stone,
                )
            }
        }
        return
    }

    val kept = offer
    if (kept != null && !kept.favorited) {
        FavoriteOffer(
            placeName = kept.placeName.ifBlank { placeName },
            area = kept.area.ifBlank { area },
            busy = busy,
            onKeep = { if (current()) viewModel.keepFavorite(kept.placeId, ::close) },
            onSkip = ::close,
        )
        return
    }

    fun canEdit() = current() && ready && offer == null && !viewModel.busy.value
    val picker = rememberMediaCellPicker(
        cells = cells,
        enabled = { canEdit() && !confirmDeleteDraft },
        onChange = { cells = it },
        onNotice = viewModel::info,
    )
    val editable = !busy && !picker.merging && canEdit()
    ComposerScaffold(
        title = "补记这次时光",
        subtitle = if (picker.merging) {
            "正在读取所选照片或视频…"
        } else if (cells.isEmpty()) {
            "添加照片或视频"
        } else {
            "已选 ${cells.size} 项 · 点击预览 · 长按排序"
        },
        onClose = ::close,
        actionEnabled = editable && cells.isNotEmpty(),
        actionLabel = "完成这次时光",
        onAction = {
            if (!canEdit() || picker.merging || cells.isEmpty()) return@ComposerScaffold
            viewModel.saveAndComplete(
                inviteId = inviteId,
                mediaId = mediaId,
                caption = caption,
                date = date,
                order = cells.map { cell ->
                    when (cell) {
                        is MediaDraftCell.Remote -> AppRepository.MediaEditOrderItem.Existing(cell.part.id)
                        is MediaDraftCell.Local -> AppRepository.MediaEditOrderItem.New(cell.uri)
                    }
                },
                onDone = { result ->
                    if (current()) {
                        if (result.favorited || result.placeId.isBlank()) close() else offer = result
                    }
                },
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
            // 去哪玩来源标识 + 邀约地点核心信息（地点照片背景，无图回退 blush）
            val photoUrl = placeImageUrl?.takeIf { it.isNotBlank() }
            var photoLoaded by remember(photoUrl) { mutableStateOf(false) }
            val onPhoto = photoUrl != null && photoLoaded
            Box(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(28.dp))
                    .background(if (photoUrl != null) Color.White else mood.blush.copy(alpha = 0.65f)),
            ) {
                if (photoUrl != null) {
                    AsyncImage(
                        model = signedMediaImageRequest(context, photoUrl),
                        contentDescription = placeName,
                        modifier = Modifier.matchParentSize(),
                        contentScale = ContentScale.Crop,
                        onSuccess = { photoLoaded = true },
                        onError = { photoLoaded = false },
                    )
                    if (onPhoto) {
                        Box(
                            Modifier
                                .matchParentSize()
                                .background(
                                    Brush.verticalGradient(
                                        listOf(Color.Black.copy(alpha = 0.22f), Color(0xFF4A2A32).copy(alpha = 0.55f)),
                                    ),
                                ),
                        )
                    }
                }
                Row(
                    Modifier.padding(20.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                ) {
                    Box(
                        Modifier
                            .size(52.dp)
                            .background(
                                if (onPhoto) Color.White.copy(alpha = 0.22f) else Color.White.copy(alpha = 0.7f),
                                CircleShape,
                            ),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(Icons.Rounded.Place, null, tint = if (onPhoto) Color.White else mood.soft)
                    }
                    Column {
                        Text(
                            "去哪玩 · 待完成邀约",
                            style = MaterialTheme.typography.labelSmall,
                            color = if (onPhoto) Color.White.copy(alpha = 0.78f) else mood.soft,
                        )
                        Text(
                            placeName,
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = FontWeight.SemiBold,
                            color = if (onPhoto) Color.White else mood.accent,
                        )
                        if (area.isNotBlank()) {
                            Text(
                                area,
                                style = MaterialTheme.typography.bodySmall,
                                color = if (onPhoto) Color.White.copy(alpha = 0.7f) else mood.stone,
                            )
                        }
                        if (address.isNotBlank()) {
                            Text(
                                address,
                                style = MaterialTheme.typography.labelSmall,
                                color = if (onPhoto) Color.White.copy(alpha = 0.7f) else mood.stone,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
            if (cells.isEmpty()) {
                Surface(
                    onClick = picker.launch,
                    enabled = editable,
                    shape = RoundedCornerShape(28.dp),
                    color = mood.softSurface,
                    border = BorderStroke(1.dp, mood.softOutline),
                    modifier = Modifier.fillMaxWidth().height(180.dp),
                ) {
                    Column(
                        Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.Center,
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Box(
                            Modifier.size(56.dp).background(mood.blush, CircleShape),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(Icons.Rounded.AddPhotoAlternate, null, tint = mood.soft, modifier = Modifier.size(28.dp))
                        }
                        Spacer(Modifier.height(12.dp))
                        Text("添加照片或视频", fontWeight = FontWeight.SemiBold, color = mood.accent)
                        Text("最多 $ComposerMaxMediaPick 项，支持混选", style = MaterialTheme.typography.bodySmall, color = mood.stone)
                    }
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    ReorderableMediaDraftGrid(
                        cells = cells,
                        canReorder = editable && cells.size > 1,
                        onReorder = { from, to ->
                            if (!canEdit() || picker.merging || from !in cells.indices || to !in cells.indices) {
                                return@ReorderableMediaDraftGrid
                            }
                            cells = cells.toMutableList().apply { add(to, removeAt(from)) }
                        },
                        onPreview = { if (editable && it in cells.indices) previewIndex = it },
                        canRemoveAt = { index ->
                            editable && when (cells.getOrNull(index)) {
                                is MediaDraftCell.Remote -> cells.size > 1
                                is MediaDraftCell.Local -> true
                                null -> false
                            }
                        },
                        onRemoveAt = { index ->
                            if (!canEdit() || picker.merging || index !in cells.indices) return@ReorderableMediaDraftGrid
                            cells = cells.toMutableList().also { it.removeAt(index) }
                        },
                        duplicateKeys = picker.duplicateKeys,
                        duplicateFlashToken = picker.duplicateFlashToken,
                    )
                    if (cells.size > 1) {
                        Text(
                            "长按拖动可调整顺序",
                            style = MaterialTheme.typography.bodySmall,
                            color = mood.stone,
                        )
                    }
                }
                if (remaining > 0) {
                    TextButton(
                        onClick = picker.launch,
                        enabled = editable,
                        colors = ButtonDefaults.textButtonColors(contentColor = mood.soft),
                    ) {
                        Icon(Icons.Rounded.AddPhotoAlternate, null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("继续添加（还可 $remaining 项）")
                    }
                }
            }
            SoftTextField(
                value = caption,
                enabled = editable,
                onValueChange = {
                    if (canEdit()) {
                        textEdited = true
                        caption = it.take(200)
                    }
                },
                label = "这一次想说…",
                placeholder = "想补一句就写在这里",
                singleLine = false,
                minLines = 3,
                modifier = Modifier.fillMaxWidth(),
            )
            LoverDateField(
                value = date,
                onValueChange = {
                    if (canEdit()) {
                        dateEdited = true
                        date = it
                    }
                },
                label = "记录日期",
                maxDate = LocalDate.now(),
                modifier = Modifier.fillMaxWidth(),
                supportingText = "优先使用草稿日期，可手动修改",
            )
            OutlinedButton(
                onClick = { confirmDeleteDraft = true },
                enabled = editable,
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(22.dp),
                border = BorderStroke(1.dp, Color(0xFFC45C5C).copy(alpha = 0.5f)),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFC45C5C)),
            ) {
                Icon(Icons.Rounded.Delete, null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(6.dp))
                Text("删除这次时光记录")
            }
        }
    }

    previewIndex?.takeIf { it in cells.indices }?.let { index ->
        MediaPreviewDialog(
            assets = mediaPreviewAssets(context, cells),
            initialIndex = index,
            caption = caption,
            mediaDate = date,
            onDismiss = { previewIndex = null },
        )
    }

    if (confirmDeleteDraft) {
        AlertDialog(
            onDismissRequest = { confirmDeleteDraft = false },
            shape = RoundedCornerShape(28.dp),
            containerColor = mood.background,
            title = { Text("删除这次时光记录？") },
            text = { Text("只会删除这条时光草稿，邀约本身会保留，之后可以重新补记。", color = mood.stone) },
            confirmButton = {
                TextButton(
                    onClick = {
                        confirmDeleteDraft = false
                        if (canEdit() && !picker.merging) viewModel.deleteDraft(mediaId, ::close)
                    },
                    colors = ButtonDefaults.textButtonColors(contentColor = Color(0xFFC45C5C)),
                ) { Text("删除") }
            },
            dismissButton = {
                TextButton(
                    onClick = { confirmDeleteDraft = false },
                    colors = ButtonDefaults.textButtonColors(contentColor = mood.stone),
                ) { Text("再想想") }
            },
        )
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
    meetDate: String,
    meetTime: String,
    onMeetDate: (String) -> Unit,
    onMeetTime: (String) -> Unit,
    onDraw: () -> Unit,
    onInvite: () -> Unit,
) {
    val mood = LocalMood.current
    PlaceCard(place = place, idle = "今天去哪儿", distance = distance)
    Spacer(modifier = Modifier.height(18.dp))
    if (place == null) {
        RoseButton("去哪玩", enabled = enabled, onClick = onDraw)
    } else {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            LoverDateField(
                value = meetDate,
                onValueChange = onMeetDate,
                label = "日期",
                minDate = LocalDate.now(ZoneId.of("Asia/Shanghai")),
                maxDate = LocalDate.now(ZoneId.of("Asia/Shanghai")).plusYears(2),
                modifier = Modifier.weight(1f),
            )
            LoverTimeField(
                value = meetTime,
                onValueChange = onMeetTime,
                label = "时间",
                modifier = Modifier.weight(1f),
            )
        }
        Spacer(modifier = Modifier.height(8.dp))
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
private fun PageEntry(label: String, onClick: () -> Unit) {
    val mood = LocalMood.current
    Text(
        label,
        modifier = Modifier
            .clip(RoundedCornerShape(14.dp))
            .background(Color.White)
            .border(1.dp, mood.softOutline, RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        color = mood.accent,
        style = MaterialTheme.typography.labelLarge,
    )
}

@Composable
private fun FilterChoice(label: String, checked: Boolean, onClick: () -> Unit) {
    val mood = LocalMood.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(if (checked) mood.blush else Color.White)
            .border(1.dp, mood.softOutline, RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(8.dp)
                .clip(CircleShape)
                .background(if (checked) mood.soft else mood.softOutline),
        )
        Text(
            label,
            modifier = Modifier.padding(start = 10.dp),
            color = if (checked) mood.accent else mood.stone,
            style = MaterialTheme.typography.bodyMedium,
        )
    }
}

@Composable
private fun PlaceCard(place: OutingPlace?, idle: String, distance: String? = null) {
    AnimatedContent(
        targetState = place,
        transitionSpec = {
            (fadeIn(androidx.compose.animation.core.tween(700)) + scaleIn(initialScale = 0.96f)) togetherWith
                fadeOut(androidx.compose.animation.core.tween(220))
        },
        label = "place",
    ) { animatedPlace ->
        var showNote by remember(animatedPlace?.id) { mutableStateOf(false) }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(280.dp)
                .clip(RoundedCornerShape(34.dp)),
            contentAlignment = Alignment.Center,
        ) {
            val remote = animatedPlace?.imageUrl?.takeIf { it.isNotBlank() }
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
            if (animatedPlace == null) {
                Text(idle, style = MaterialTheme.typography.headlineMedium, color = Color.White)
            } else {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.padding(28.dp),
                ) {
                    if (animatedPlace.category.isNotBlank()) {
                        Text(
                            animatedPlace.category,
                            color = Color.White.copy(alpha = 0.78f),
                            style = MaterialTheme.typography.labelSmall,
                        )
                        Spacer(modifier = Modifier.height(8.dp))
                    }
                    Text(animatedPlace.name, style = MaterialTheme.typography.headlineMedium, color = Color.White, textAlign = TextAlign.Center)
                    Spacer(modifier = Modifier.height(10.dp))
                    Text(animatedPlace.blurb, color = Color.White.copy(alpha = 0.92f), textAlign = TextAlign.Center, style = MaterialTheme.typography.bodyLarge)
                    Spacer(modifier = Modifier.height(8.dp))
                    Text(animatedPlace.area, color = Color.White.copy(alpha = 0.78f), style = MaterialTheme.typography.labelSmall)
                    if (animatedPlace.address.isNotBlank()) {
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(
                            animatedPlace.address,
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
                if (animatedPlace.note.isNotBlank()) {
                    Box(
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .padding(14.dp)
                            .size(32.dp)
                            .clip(CircleShape)
                            .background(Color(0xEBFFFCFB))
                            .clickable { showNote = true },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            Icons.Rounded.Info,
                            contentDescription = "注意事项",
                            tint = Color(0xFFB84F66),
                            modifier = Modifier.size(18.dp),
                        )
                    }
                }
            }
            if (showNote && animatedPlace != null && animatedPlace.note.isNotBlank()) {
                val mood = LocalMood.current
                AlertDialog(
                    onDismissRequest = { showNote = false },
                    shape = RoundedCornerShape(28.dp),
                    containerColor = mood.background,
                    title = { Text("注意事项", color = mood.accent) },
                    text = { Text(animatedPlace.note, color = mood.stone) },
                    confirmButton = {
                        TextButton(onClick = { showNote = false }) {
                            Text("知道了", color = mood.soft)
                        }
                    },
                )
            }
        }
    }
}

@Composable
private fun AgreedPlanCard(
    place: OutingPlace,
    whenText: String,
    meNickname: String,
    meAvatarUrl: String?,
    partnerNickname: String,
    partnerAvatarUrl: String?,
    canComplete: Boolean = false,
    busy: Boolean = false,
    onComplete: () -> Unit = {},
) {
    val mood = LocalMood.current
    var showNote by remember(place.id) { mutableStateOf(false) }
    val detail = listOf(whenText, place.area).filter { it.isNotBlank() }.joinToString(" · ")
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(232.dp)
            .clip(RoundedCornerShape(34.dp)),
    ) {
        val remote = place.imageUrl?.takeIf { it.isNotBlank() }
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
                            Color.Black.copy(alpha = 0.08f),
                            Color(0xFF4A2A32).copy(alpha = 0.72f),
                        ),
                    ),
                ),
        )
        Column(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .padding(start = 22.dp, end = 22.dp, bottom = 20.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                // 双人叠放小头像（白环保证照片上的对比度），与「我们」页双圆像同族
                Box(Modifier.width(56.dp).height(32.dp)) {
                    Box(Modifier.align(Alignment.CenterStart)) {
                        InviteAvatar(nickname = meNickname, avatarUrl = meAvatarUrl)
                    }
                    Box(Modifier.align(Alignment.CenterEnd)) {
                        InviteAvatar(nickname = partnerNickname, avatarUrl = partnerAvatarUrl)
                    }
                }
                Spacer(Modifier.width(8.dp))
                Text("约定好了", color = Color.White.copy(alpha = 0.82f), style = MaterialTheme.typography.labelSmall)
            }
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                place.name,
                color = Color.White,
                style = MaterialTheme.typography.headlineMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (detail.isNotBlank() || canComplete) {
                Spacer(modifier = Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        detail,
                        modifier = Modifier.weight(1f),
                        color = Color.White.copy(alpha = 0.9f),
                        style = MaterialTheme.typography.bodyMedium,
                    )
                    if (canComplete) {
                        TextButton(
                            onClick = onComplete,
                            enabled = !busy,
                            modifier = Modifier
                                .border(1.dp, Color.White.copy(alpha = 0.65f), RoundedCornerShape(14.dp)),
                            contentPadding = PaddingValues(horizontal = 14.dp, vertical = 2.dp),
                        ) {
                            Text("完成", color = Color.White, style = MaterialTheme.typography.labelLarge)
                        }
                    }
                }
            }
            if (place.address.isNotBlank()) {
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    place.address,
                    color = Color.White.copy(alpha = 0.74f),
                    style = MaterialTheme.typography.labelSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (place.note.isNotBlank()) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(14.dp)
                    .size(32.dp)
                    .clip(CircleShape)
                    .background(Color(0xEBFFFCFB))
                    .clickable { showNote = true },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    Icons.Rounded.Info,
                    contentDescription = "注意事项",
                    tint = Color(0xFFB84F66),
                    modifier = Modifier.size(18.dp),
                )
            }
        }
    }
    if (showNote && place.note.isNotBlank()) {
        AlertDialog(
            onDismissRequest = { showNote = false },
            shape = RoundedCornerShape(28.dp),
            containerColor = mood.background,
            title = { Text("注意事项", color = mood.accent) },
            text = { Text(place.note, color = mood.stone) },
            confirmButton = {
                TextButton(onClick = { showNote = false }) {
                    Text("知道了", color = mood.soft)
                }
            },
        )
    }
}

@Composable
private fun PlanAction(text: String, onClick: () -> Unit) {
    val mood = LocalMood.current
    Text(
        text,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(28.dp))
            .background(Color.White)
            .border(1.dp, mood.softOutline, RoundedCornerShape(28.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 14.dp),
        color = mood.accent,
        style = MaterialTheme.typography.titleMedium,
        textAlign = TextAlign.Center,
    )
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

/**
 * 首页「去哪玩」邀约卡：与天数卡同族的 blush→peach 渐变圆角卡。
 * recipient+pending 完整卡（可快速接受/拒绝）；initiator+pending 紧凑等待变体（可取消）；
 * accepted 成功条（由首页短暂停留后收起）。整卡点击进 OutingScreen 详情。
 */
@Composable
internal fun OutingInviteCard(
    invite: OutingInvite,
    inviterNickname: String,
    inviterAvatarUrl: String?,
    busy: Boolean,
    onAccept: () -> Unit,
    onDecline: () -> Unit,
    onCancel: () -> Unit,
    onOpen: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val mood = LocalMood.current
    val nickname = inviterNickname.trim().ifBlank { "TA" }
    AnimatedContent(
        targetState = invite.status == "accepted",
        transitionSpec = { fadeIn(tween(220)) togetherWith fadeOut(tween(220)) },
        label = "invite-state",
        modifier = modifier,
    ) { accepted ->
        if (accepted) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(28.dp))
                    .background(mood.softSurface)
                    .border(1.dp, mood.softOutline, RoundedCornerShape(28.dp))
                    .clickable(onClick = onOpen)
                    .padding(horizontal = 18.dp, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("✓", color = mood.soft, style = MaterialTheme.typography.titleMedium)
                Spacer(Modifier.width(10.dp))
                Text(
                    "已约定 · " + listOfNotNull(
                        formatMeetAt(invite.meetAt),
                        invite.place.name.takeIf { it.isNotBlank() },
                    ).joinToString(" "),
                    color = mood.accent,
                    style = MaterialTheme.typography.bodyMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        } else {
            val recipient = invite.role == "recipient"
            val pulse = rememberInfiniteTransition(label = "invite-card-pulse")
            val breath by pulse.animateFloat(
                initialValue = 1f,
                targetValue = 1.03f,
                animationSpec = infiniteRepeatable(
                    animation = tween(1400, easing = FastOutSlowInEasing),
                    repeatMode = RepeatMode.Reverse,
                ),
                label = "breath",
            )
            val buttonScale = if (recipient && !busy) breath else 1f
            // 地点图做背景：与 PlaceCard 同族的暖暗遮罩 + 白字层次；无图/加载失败回退渐变软卡
            val photoUrl = invite.place.imageUrl?.takeIf { it.isNotBlank() }
            var photoLoaded by remember(photoUrl) { mutableStateOf(false) }
            val onPhoto = photoUrl != null && photoLoaded
            val nameColor = if (onPhoto) Color.White else mood.accent
            val nickColor = if (onPhoto) Color.White.copy(alpha = 0.92f) else mood.accent
            val labelColor = if (onPhoto) Color.White.copy(alpha = 0.7f) else mood.stone
            val leadColor = if (onPhoto) Color.White.copy(alpha = 0.78f) else mood.stone
            val metaColor = if (onPhoto) Color.White.copy(alpha = 0.78f) else mood.stone
            val quietColor = if (onPhoto) Color.White.copy(alpha = 0.85f) else mood.stone
            Box(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(28.dp))
                    .clickable(onClick = onOpen),
            ) {
                Box(
                    Modifier
                        .matchParentSize()
                        .background(
                            Brush.linearGradient(listOf(mood.blush, mood.peach.copy(alpha = 0.55f))),
                        ),
                )
                if (photoUrl != null) {
                    AsyncImage(
                        model = signedMediaImageRequest(LocalContext.current, photoUrl),
                        contentDescription = invite.place.name,
                        modifier = Modifier.matchParentSize(),
                        contentScale = ContentScale.Crop,
                        onSuccess = { photoLoaded = true },
                        onError = { photoLoaded = false },
                    )
                    if (onPhoto) {
                        Box(
                            Modifier
                                .matchParentSize()
                                .background(
                                    Brush.verticalGradient(
                                        listOf(
                                            Color.Black.copy(alpha = 0.22f),
                                            Color(0xFF4A2A32).copy(alpha = 0.55f),
                                        ),
                                    ),
                                ),
                        )
                    }
                }
                if (!onPhoto) {
                    LoverLogoPhoto(
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .padding(10.dp)
                            .graphicsLayer {
                                rotationZ = 12f
                                alpha = 0.14f
                            },
                        size = 64.dp,
                    )
                }
                Column(
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 18.dp, vertical = 16.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        InviteAvatar(nickname = nickname, avatarUrl = inviterAvatarUrl)
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                nickname,
                                style = MaterialTheme.typography.bodyMedium,
                                color = nickColor,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                if (recipient) "OUTING INVITE · 去哪玩邀约" else "OUTING INVITE · 已邀请",
                                style = MaterialTheme.typography.labelSmall,
                                color = labelColor,
                                letterSpacing = 1.2.sp,
                            )
                        }
                    }
                    Spacer(Modifier.height(10.dp))
                    Text(
                        if (recipient) "我们一起去" else "已邀请 TA 去",
                        style = MaterialTheme.typography.bodyMedium,
                        color = leadColor,
                    )
                    Text(
                        if (recipient) "${invite.place.name} 玩呀" else invite.place.name,
                        style = MaterialTheme.typography.titleLarge,
                        color = nameColor,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Spacer(Modifier.height(4.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            Icons.Rounded.Place,
                            null,
                            tint = metaColor,
                            modifier = Modifier.size(12.dp),
                        )
                        Spacer(Modifier.width(4.dp))
                        Text(
                            buildList {
                                if (invite.place.area.isNotBlank()) add(invite.place.area)
                                formatMeetAt(invite.meetAt)?.let { add(it) }
                                if (!recipient) add("等 TA 回应")
                            }.joinToString(" · "),
                            style = MaterialTheme.typography.bodySmall,
                            color = metaColor,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    if (invite.place.address.isNotBlank()) {
                        Spacer(Modifier.height(4.dp))
                        Text(
                            invite.place.address,
                            style = MaterialTheme.typography.labelSmall,
                            color = metaColor,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Spacer(Modifier.height(14.dp))
                    if (recipient) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Button(
                                onClick = onAccept,
                                enabled = !busy,
                                modifier = Modifier
                                    .weight(1f)
                                    .height(40.dp)
                                    .graphicsLayer {
                                        scaleX = buttonScale
                                        scaleY = buttonScale
                                    },
                                shape = RoundedCornerShape(20.dp),
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = mood.soft,
                                    contentColor = Color.White,
                                ),
                                contentPadding = PaddingValues(horizontal = 12.dp),
                            ) {
                                Text(
                                    "好呀，一起去",
                                    style = MaterialTheme.typography.bodyMedium,
                                    maxLines = 1,
                                )
                            }
                            TextButton(onClick = onDecline, enabled = !busy) {
                                Text(
                                    "下次再说",
                                    color = quietColor,
                                    style = MaterialTheme.typography.bodyMedium,
                                )
                            }
                        }
                    } else {
                        TextButton(
                            onClick = onCancel,
                            enabled = !busy,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(
                                "取消邀请",
                                color = quietColor,
                                style = MaterialTheme.typography.bodyMedium,
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun InviteAvatar(nickname: String, avatarUrl: String?) {
    val mood = LocalMood.current
    Box(
        Modifier
            .size(32.dp)
            .background(Color.White, CircleShape)
            .padding(2.dp),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .fillMaxSize()
                .clip(CircleShape)
                .background(mood.soft.copy(alpha = 0.9f)),
            contentAlignment = Alignment.Center,
        ) {
            if (!avatarUrl.isNullOrBlank()) {
                val context = LocalContext.current
                AsyncImage(
                    model = signedMediaImageRequest(context, avatarUrl),
                    contentDescription = nickname,
                    modifier = Modifier.fillMaxSize(),
                    contentScale = ContentScale.Crop,
                )
            } else {
                Text(
                    nickname.take(1),
                    color = Color.White,
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
        }
    }
}

private fun outingBackdrop(): Int = R.drawable.outing_idle

@Composable
internal fun OutingEntryBall(
    glowing: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val mood = LocalMood.current
    val glow = rememberInfiniteTransition(label = "invite-glow")
    val pulse by glow.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(1400, easing = FastOutSlowInEasing),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "pulse",
    )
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
        val layoutWidth = maxWidth
        val layoutHeight = maxHeight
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
                },
            contentAlignment = Alignment.Center,
        ) {
            if (glowing && !dragging) {
                Box(
                    Modifier
                        .size(ball)
                        .graphicsLayer {
                            val spread = 1.08f + 0.46f * pulse
                            scaleX = spread
                            scaleY = spread
                            alpha = 0.62f - 0.46f * pulse
                        }
                        .background(mood.accent, CircleShape),
                )
            }
            Box(
                modifier = Modifier
                    .matchParentSize()
                    .shadow(if (dragging) 16.dp else 6.dp, CircleShape)
                    .clip(CircleShape)
                    .background(mood.soft)
                    .pointerInput(Unit) {
                        detectTapGestures(onTap = { openPage() })
                    }
                    .pointerInput(layoutWidth, layoutHeight) {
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
                Text(
                    "玩",
                    color = Color.White,
                    fontSize = 22.sp,
                    fontWeight = FontWeight.Medium,
                    fontFamily = FontFamily.Serif,
                )
            }
        }
    }
}

@Composable
private fun ChoiceField(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val mood = LocalMood.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White)
            .border(1.dp, mood.softOutline, RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 10.dp),
    ) {
        Text(label, color = mood.stone, style = MaterialTheme.typography.labelMedium)
        Text(
            value,
            modifier = Modifier.padding(top = 2.dp),
            color = mood.accent,
            style = MaterialTheme.typography.bodyLarge,
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CityChoiceSheet(
    cities: List<String>,
    selected: String,
    onPick: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val mood = LocalMood.current
    var query by rememberSaveable { mutableStateOf("") }
    val shown = remember(cities, query) { cities.filter { cityMatchesQuery(it, query) } }
    val listMax = (LocalConfiguration.current.screenHeightDp * 0.46f).dp.coerceIn(220.dp, 420.dp)
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = mood.background,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        dragHandle = {
            Box(
                modifier = Modifier
                    .padding(top = 12.dp, bottom = 4.dp)
                    .height(4.dp)
                    .fillMaxWidth(0.12f)
                    .clip(RoundedCornerShape(2.dp))
                    .background(mood.softOutline),
            )
        },
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = listMax + 168.dp)
                .padding(horizontal = 22.dp)
                .padding(bottom = 28.dp),
        ) {
            Text(
                "选择城市",
                color = mood.accent,
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Medium,
            )
            Spacer(modifier = Modifier.height(12.dp))
            SoftTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = "城市或首字母",
                modifier = Modifier.fillMaxWidth(),
            )
            if (shown.isNotEmpty()) {
                Spacer(modifier = Modifier.height(8.dp))
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = listMax)
                        .verticalScroll(rememberScrollState()),
                ) {
                    shown.forEach { label ->
                        FilterOption(label, label == selected) { onPick(label) }
                    }
                }
            }
        }
    }
}

private val cityPinyin: Transliterator by lazy(LazyThreadSafetyMode.NONE) {
    Transliterator.getInstance("Han-Latin/Names; Latin-ASCII; Lower")
}

private fun cityMatchesQuery(city: String, rawQuery: String): Boolean {
    val query = rawQuery.trim()
    if (query.isEmpty()) return true
    if (city.contains(query, ignoreCase = true)) return true
    val letters = query.lowercase().filter { it in 'a'..'z' }
    if (letters.isEmpty() || letters.length != query.count { !it.isWhitespace() }) return false
    val spelling = runCatching { cityPinyin.transliterate(city) }.getOrDefault("")
    val full = spelling.filter { it in 'a'..'z' }
    if (full.isEmpty()) return false
    val initials = spelling
        .split(Regex("[^a-zA-Z]+"))
        .filter { it.isNotEmpty() }
        .map { it.first().lowercaseChar() }
        .joinToString("")
    return full.contains(letters) || initials.contains(letters)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ChoiceSheet(
    title: String,
    labels: List<String>,
    selected: String,
    onPick: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val mood = LocalMood.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = mood.background,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        dragHandle = {
            Box(
                modifier = Modifier
                    .padding(top = 12.dp, bottom = 4.dp)
                    .height(4.dp)
                    .fillMaxWidth(0.12f)
                    .clip(RoundedCornerShape(2.dp))
                    .background(mood.softOutline),
            )
        },
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 22.dp)
                .padding(bottom = 28.dp),
        ) {
            Text(
                title,
                color = mood.accent,
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Medium,
            )
            Spacer(modifier = Modifier.height(8.dp))
            labels.forEach { label ->
                FilterOption(label, label == selected) { onPick(label) }
            }
        }
    }
}

@Composable
private fun FilterOption(label: String, selected: Boolean, onClick: () -> Unit) {
    val mood = LocalMood.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            label,
            modifier = Modifier.weight(1f),
            color = if (selected) mood.accent else mood.stone,
            style = MaterialTheme.typography.bodyLarge,
            fontWeight = if (selected) FontWeight.Medium else FontWeight.Normal,
        )
        if (selected) {
            Box(
                modifier = Modifier
                    .size(8.dp)
                    .clip(CircleShape)
                    .background(mood.soft),
            )
        }
    }
}

private fun nextShanghaiHour(): ZonedDateTime {
    val zone = ZoneId.of("Asia/Shanghai")
    return ZonedDateTime.now(zone).plusHours(1).withMinute(0).withSecond(0).withNano(0)
}

private fun meetAtIso(date: String, time: String): String {
    val localDate = LocalDate.parse(date)
    val parts = time.split(":")
    val hour = parts.getOrNull(0)?.toIntOrNull() ?: 0
    val minute = parts.getOrNull(1)?.toIntOrNull() ?: 0
    return ZonedDateTime.of(localDate, java.time.LocalTime.of(hour, minute), ZoneId.of("Asia/Shanghai"))
        .format(DateTimeFormatter.ISO_OFFSET_DATE_TIME)
}

private fun planSortKey(memory: PendingOutingMemory): String {
    val meet = memory.meetAt?.takeIf { it.isNotBlank() }
    return meet ?: memory.mediaDate
}

private fun planPlace(memory: PendingOutingMemory, catalog: List<OutingPlace>): OutingPlace {
    val matched = catalog.firstOrNull { it.city == memory.city && it.name == memory.placeName }
    return OutingPlace(
        id = memory.placeId.ifBlank { matched?.id ?: memory.id },
        city = memory.city,
        name = memory.placeName,
        blurb = memory.blurb.ifBlank { matched?.blurb.orEmpty() },
        note = memory.note.ifBlank { matched?.note.orEmpty() },
        area = memory.area.ifBlank { matched?.area.orEmpty() },
        address = memory.address.ifBlank { matched?.address.orEmpty() },
        category = matched?.category.orEmpty(),
        imageUrl = memory.imageUrl?.takeIf { it.isNotBlank() } ?: matched?.imageUrl,
    )
}

private fun planWhen(memory: PendingOutingMemory): String {
    formatMeetAt(memory.meetAt)?.let { return it }
    val parsed = runCatching { LocalDate.parse(memory.mediaDate.take(10)) }.getOrNull()
    return if (parsed != null) "${parsed.monthValue}月${parsed.dayOfMonth}日" else memory.mediaDate
}

private fun formatMeetAt(iso: String?): String? {
    if (iso.isNullOrBlank()) return null
    val instant = runCatching { Instant.parse(iso) }.getOrNull()
        ?: runCatching { java.time.OffsetDateTime.parse(iso).toInstant() }.getOrNull()
        ?: return null
    val local = instant.atZone(ZoneId.of("Asia/Shanghai"))
    return "${local.monthValue}月${local.dayOfMonth}日 %02d:%02d".format(local.hour, local.minute)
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
            mediaResult {
                if (manager.isProviderEnabled(provider)) manager.getLastKnownLocation(provider) else null
            }.getOrNull()
        } ?: return null
    return location.latitude to location.longitude
}

private data class HereReading(val location: Location?, val coarse: Boolean)

@android.annotation.SuppressLint("MissingPermission")
private suspend fun preciseLocation(context: Context): HereReading {
    val manager = context.getSystemService(LocationManager::class.java)
    if (manager == null) {
        hereLog("系统没有定位服务")
        return HereReading(null, false)
    }
    val gpsOn = providerEnabled(manager, LocationManager.GPS_PROVIDER)
    val networkOn = providerEnabled(manager, LocationManager.NETWORK_PROVIDER)
    val gpsKnown = knownLocation(manager, LocationManager.GPS_PROVIDER)
    val networkKnown = knownLocation(manager, LocationManager.NETWORK_PROVIDER)
    hereLog(
        "定位开关 gps=$gpsOn network=$networkOn ${describeFix("gps缓存", gpsKnown)} ${describeFix("网络缓存", networkKnown)}",
    )
    val cached = preferFix(null, gpsKnown).let { preferFix(it, networkKnown) }
    if (cached != null && System.currentTimeMillis() - cached.time < 120_000) {
        hereLog(acceptMessage("使用两分钟内的缓存", cached))
        return HereReading(cached, false)
    }
    if (!gpsOn && !networkOn) {
        hereLog("GPS 和网络定位都已关闭")
        return HereReading(null, recentCoarse(gpsKnown) != null || recentCoarse(networkKnown) != null)
    }
    val holder = LocationHold(cached, preferCoarse(recentCoarse(gpsKnown), recentCoarse(networkKnown)))
    val fix = CompletableDeferred<Unit>()
    val listener = object : LocationListener {
        override fun onLocationChanged(location: Location) {
            if (!fix.isActive || !coordinatePresent(location)) return
            if (coordinateUsable(location)) {
                holder.best = preferFix(holder.best, location)
                if (location.accuracy in 1f..50f) fix.complete(Unit)
            } else if (location.accuracy > 50f) {
                holder.coarse = preferCoarse(holder.coarse, location)
            }
        }

        // Android 8–10 的 LocationListener 没有这些方法的默认实现。
        override fun onProviderEnabled(provider: String) = Unit
        override fun onProviderDisabled(provider: String) = Unit
        @Deprecated("API 29 以后不再调用")
        override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
    }
    try {
        withTimeoutOrNull(15_000) {
            var listening = false
            for (provider in listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)) {
                if (!isActive || !fix.isActive) break
                if (!providerEnabled(manager, provider)) continue
                val started = mediaResult {
                    manager.requestLocationUpdates(provider, 500L, 0f, listener, Looper.getMainLooper())
                }.onFailure { error ->
                    hereLog("$provider 更新失败 ${error.message ?: error.javaClass.simpleName}")
                }.isSuccess
                listening = listening || started
            }
            if (listening) fix.await()
        }
    } finally {
        fix.cancel()
        mediaResult { manager.removeUpdates(listener) }
            .onFailure { hereLog("停止定位失败 ${it.javaClass.simpleName}") }
    }
    val best = holder.best?.takeIf { coordinateUsable(it) }
    val coarse = best == null && holder.coarse != null
    hereLog(
        when {
            best != null -> acceptMessage("等到定位", best)
            coarse -> "最好的定位精度 ${holder.coarse?.accuracy} 米，超过 50 米，不采用"
            else -> "15 秒内没有可用坐标"
        },
    )
    return HereReading(best, coarse)
}

private fun coordinatePresent(location: Location): Boolean {
    if (!location.latitude.isFinite() || !location.longitude.isFinite()) return false
    return location.latitude != 0.0 || location.longitude != 0.0
}

private fun recentCoarse(location: Location?): Location? {
    if (location == null || !coordinatePresent(location) || location.accuracy <= 50f) return null
    val age = System.currentTimeMillis() - location.time
    if (age < 0 || age >= 120_000) return null
    return location
}

private fun preferCoarse(current: Location?, next: Location?): Location? {
    if (next == null) return current
    if (current == null || next.accuracy < current.accuracy) return next
    return current
}

private fun coordinateUsable(location: Location): Boolean {
    if (!location.latitude.isFinite() || !location.longitude.isFinite()) return false
    if (location.latitude == 0.0 && location.longitude == 0.0) return false
    return location.accuracy <= 0f || location.accuracy <= 50f
}

private fun preferFix(current: Location?, next: Location?): Location? {
    if (next == null || !coordinateUsable(next)) return current
    if (current == null || !coordinateUsable(current)) return next
    val nextKnown = next.accuracy > 0f
    val currentKnown = current.accuracy > 0f
    if (nextKnown && !currentKnown) return next
    if (nextKnown && currentKnown && next.accuracy < current.accuracy) return next
    if (!nextKnown && !currentKnown && next.time >= current.time) return next
    return current
}

private fun acceptMessage(prefix: String, location: Location): String {
    val accuracy = if (location.accuracy <= 0f) "系统没给精度" else "精度 ${location.accuracy} 米"
    return "$prefix provider=${location.provider} $accuracy，采用"
}

private fun describeFix(label: String, location: Location?): String {
    if (location == null) return "$label=无"
    val ageSeconds = ((System.currentTimeMillis() - location.time) / 1000).coerceAtLeast(0)
    return "$label=${location.accuracy}米/${ageSeconds}秒前"
}

private const val HERE_LOG = "LoverHere"

private fun hereLog(message: String) {
    if (!BuildConfig.DEBUG) return
    runCatching { Log.w(HERE_LOG, message) }
}

private class LocationHold(
    @Volatile var best: Location?,
    @Volatile var coarse: Location? = null,
)

private const val HERE_COARSE = "当前地理定位有偏差，暂时无法使用"
private const val HERE_MISSING = "没有拿到当前位置"
private const val HERE_PERMISSION = "需要允许定位，才能使用当前位置"
private const val HERE_ADDRESS = "当前位置已拿到，地址没有解析出来"

private fun providerEnabled(manager: LocationManager, provider: String): Boolean =
    mediaResult { manager.isProviderEnabled(provider) }.getOrDefault(false)

@android.annotation.SuppressLint("MissingPermission")
private fun knownLocation(manager: LocationManager, provider: String): Location? =
    mediaResult { if (providerEnabled(manager, provider)) manager.getLastKnownLocation(provider) else null }.getOrNull()

private suspend fun localHereAddress(context: Context, location: Location): com.lover.app.core.model.HereAddress? {
    if (!Geocoder.isPresent()) return null
    val geocoder = Geocoder(context, Locale.CHINA)
    val address = runCatching {
        if (Build.VERSION.SDK_INT >= 33) {
            suspendCancellableCoroutine<Address?> { cont ->
                geocoder.getFromLocation(location.latitude, location.longitude, 1, object : Geocoder.GeocodeListener {
                    override fun onGeocode(addresses: MutableList<Address>) {
                        if (cont.isActive) cont.resume(addresses.firstOrNull())
                    }

                    override fun onError(errorMessage: String?) {
                        if (cont.isActive) cont.resume(null)
                    }
                })
            }
        } else {
            withContext(Dispatchers.IO) {
                @Suppress("DEPRECATION")
                geocoder.getFromLocation(location.latitude, location.longitude, 1)?.firstOrNull()
            }
        }
    }.getOrNull() ?: return null
    val city = listOf(address.locality, address.subAdminArea, address.adminArea)
        .map { it.orEmpty().trim() }
        .firstOrNull { it.isNotEmpty() }
        .orEmpty()
    val pieces = listOf(address.subLocality, address.thoroughfare, address.subThoroughfare)
        .map { it.orEmpty().trim() }
        .filter { it.isNotEmpty() }
        .distinct()
    var detail = pieces.joinToString("")
    if (detail.isEmpty()) detail = address.featureName.orEmpty().trim()
    for (prefix in listOf(address.adminArea, address.locality, city, "南京市", "南京")) {
        val text = prefix.orEmpty().trim()
        if (text.isNotEmpty() && detail.startsWith(text)) detail = detail.removePrefix(text)
    }
    detail = detail.replace(Regex("\\s+"), "")
    if (city.isEmpty() && detail.isEmpty()) return null
    return com.lover.app.core.model.HereAddress(city = city, detail = detail)
}

private fun matchOutingCity(located: String, cities: List<String>): String? {
    val raw = located.trim()
    if (raw.isEmpty()) return null
    val bare = bareCityName(raw)
    return cities.firstOrNull { it == raw || it == bare || raw.startsWith(it) || bare.startsWith(it) }
}

private fun bareCityName(name: String): String {
    val trimmed = name.trim()
    return when {
        trimmed.endsWith("地区") && trimmed.length > 2 -> trimmed.removeSuffix("地区")
        trimmed.endsWith("市") || trimmed.endsWith("州") || trimmed.endsWith("盟") -> trimmed.dropLast(1)
        else -> trimmed
    }
}

private data class PlacePick(val place: OutingPlace, val seen: Set<String>)

/** 这一轮里已经出现过的不再抽。符合条件的都出现过后，下一次才重新开始，允许重复。 */
private fun pickPlace(places: List<OutingPlace>, seen: Set<String>): PlacePick? {
    if (places.isEmpty()) return null
    val fresh = places.filter { it.id !in seen }
    val source = fresh.ifEmpty { places }
    val place = source.random()
    val nextSeen = if (fresh.isEmpty()) setOf(place.id) else seen + place.id
    return PlacePick(place, nextSeen)
}

@Composable
private fun FavoriteOffer(
    placeName: String,
    area: String,
    busy: Boolean,
    onKeep: () -> Unit,
    onSkip: () -> Unit,
) {
    val mood = LocalMood.current
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(mood.background)
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(horizontal = 28.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text("这次去过了", style = MaterialTheme.typography.labelSmall, color = mood.soft)
        Text(
            placeName,
            modifier = Modifier.padding(top = 8.dp),
            style = MaterialTheme.typography.headlineMedium,
            color = mood.accent,
            textAlign = TextAlign.Center,
        )
        if (area.isNotBlank()) {
            Text(
                area,
                modifier = Modifier.padding(top = 6.dp),
                color = mood.stone,
                style = MaterialTheme.typography.bodyMedium,
            )
        }
        Text(
            "要收进我们喜欢的地址吗？之后两个人都可以从这座城市的喜欢里挑选。",
            modifier = Modifier.padding(top = 18.dp, bottom = 28.dp),
            color = mood.stone,
            style = MaterialTheme.typography.bodyMedium,
            textAlign = TextAlign.Center,
        )
        Button(
            onClick = onKeep,
            enabled = !busy,
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(28.dp),
            colors = ButtonDefaults.buttonColors(containerColor = mood.soft, contentColor = Color.White),
        ) { Text("收藏我们喜欢的地址") }
        TextButton(onClick = onSkip, enabled = !busy, modifier = Modifier.padding(top = 8.dp)) {
            Text("先不收藏", color = mood.stone)
        }
    }
}

@Composable
private fun FavoritePlacesScreen(
    onClose: () -> Unit,
    viewModel: OutingViewModel,
    onAgain: (String) -> Unit,
) {
    val mood = LocalMood.current
    var items by remember { mutableStateOf<List<OutingPlace>>(emptyList()) }
    var ready by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var dropTarget by remember { mutableStateOf<OutingPlace?>(null) }
    var reloadTick by remember { mutableStateOf(0) }
    val busy by viewModel.busy.collectAsStateWithLifecycle()
    LaunchedEffect(reloadTick) {
        mediaResult { viewModel.favorites() }
            .onSuccess {
                items = it
                failed = false
            }
            .onFailure { failed = true }
        ready = true
    }
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(mood.background)
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(horizontal = 22.dp, vertical = 8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onClose) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回", tint = mood.accent)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text("我们喜欢的地址", style = MaterialTheme.typography.headlineMedium, color = mood.accent.copy(alpha = 0.92f))
                Text("这一对关系一起收下的地方", style = MaterialTheme.typography.labelSmall, color = mood.stone)
            }
        }
        when {
            !ready -> Spacer(Modifier.height(24.dp))
            failed -> Text(
                "喜欢的地址暂时没加载出来",
                modifier = Modifier.fillMaxWidth().padding(top = 48.dp),
                textAlign = TextAlign.Center,
                color = mood.stone,
            )
            items.isEmpty() -> Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 48.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                LoverLogoPhoto(
                    modifier = Modifier.graphicsLayer { rotationZ = 12f; alpha = 0.14f },
                    size = 64.dp,
                )
                Text(
                    "还没有我们喜欢的地址",
                    textAlign = TextAlign.Center,
                    color = mood.stone,
                )
            }
            else -> Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(top = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                items.forEach { place ->
                    FavoritePlaceCard(
                        place,
                        busy = busy,
                        onDrop = { dropTarget = place },
                        onAgain = { onAgain(place.id) },
                    )
                }
                Spacer(Modifier.height(24.dp))
            }
        }
        dropTarget?.let { target ->
            AlertDialog(
                onDismissRequest = { dropTarget = null },
                shape = RoundedCornerShape(28.dp),
                containerColor = mood.background,
                title = { Text("取消喜欢这个地址？") },
                text = { Text("取消后它会从我们喜欢的地址里移除，不影响已有的邀约记录。") },
                confirmButton = {
                    TextButton(
                        onClick = {
                            dropTarget = null
                            viewModel.dropFavorite(target.id) { reloadTick++ }
                        },
                    ) { Text("取消喜欢", color = mood.accent) }
                },
                dismissButton = {
                    TextButton(onClick = { dropTarget = null }) {
                        Text("先留着", color = mood.stone)
                    }
                },
            )
        }
    }
}

@Composable
private fun FavoritePlaceCard(
    place: OutingPlace,
    busy: Boolean,
    onDrop: () -> Unit,
    onAgain: () -> Unit,
) {
    val mood = LocalMood.current
    val photoUrl = place.imageUrl?.takeIf { it.isNotBlank() }
    var photoLoaded by remember(photoUrl) { mutableStateOf(false) }
    val onPhoto = photoUrl != null && photoLoaded
    val nameColor = if (onPhoto) Color.White else mood.accent
    val actionColor = if (onPhoto) Color.White.copy(alpha = 0.78f) else mood.stone
    val metaColor = if (onPhoto) Color.White.copy(alpha = 0.7f) else mood.stone
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(28.dp))
            .background(Color.White),
    ) {
        if (photoUrl != null) {
            AsyncImage(
                model = signedMediaImageRequest(LocalContext.current, photoUrl),
                contentDescription = place.name,
                modifier = Modifier.matchParentSize(),
                contentScale = ContentScale.Crop,
                onSuccess = { photoLoaded = true },
                onError = { photoLoaded = false },
            )
            if (onPhoto) {
                Box(
                    Modifier
                        .matchParentSize()
                        .background(
                            Brush.verticalGradient(
                                listOf(Color.Black.copy(alpha = 0.22f), Color(0xFF4A2A32).copy(alpha = 0.55f)),
                            ),
                        ),
                )
            }
        }
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 18.dp, vertical = 16.dp),
        ) {
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    place.name,
                    modifier = Modifier
                        .weight(1f)
                        .basicMarquee(iterations = Int.MAX_VALUE, initialDelayMillis = 600),
                    color = nameColor,
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                )
                Text(
                    "喜欢",
                    modifier = Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (onPhoto) Color.White.copy(alpha = 0.22f) else mood.soft)
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                    color = Color.White,
                    style = MaterialTheme.typography.labelMedium,
                )
            }
            if (place.area.isNotBlank()) {
                Text(
                    place.area,
                    modifier = Modifier.padding(top = 4.dp),
                    color = metaColor,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            if (place.address.isNotBlank()) {
                Text(
                    place.address,
                    modifier = Modifier.padding(top = 2.dp),
                    color = metaColor,
                    style = MaterialTheme.typography.labelSmall,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Row(
                modifier = Modifier.padding(top = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    place.city,
                    modifier = Modifier.weight(1f),
                    color = metaColor,
                    style = MaterialTheme.typography.labelSmall,
                )
                TextButton(
                    onClick = onDrop,
                    enabled = !busy,
                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                ) {
                    Text("取消喜欢", color = actionColor, style = MaterialTheme.typography.labelLarge)
                }
                TextButton(
                    onClick = onAgain,
                    enabled = !busy,
                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                ) {
                    Text(
                        "再去一次",
                        color = if (onPhoto) Color.White else mood.accent,
                        style = MaterialTheme.typography.labelLarge,
                    )
                }
            }
        }
    }
}

@Composable
private fun OutingHistoryScreen(
    onClose: () -> Unit,
    viewModel: OutingViewModel,
    onOpenMemory: (String) -> Unit,
    onOpenMakeUp: (PendingOutingMemory) -> Unit,
    onMakeUp: (String) -> Unit,
) {
    val mood = LocalMood.current
    val scope = rememberCoroutineScope()
    val epoch = remember { viewModel.data.value.sessionEpoch }
    var items by remember { mutableStateOf<List<OutingHistoryItem>>(emptyList()) }
    val kept = items.filter { it.status == "pending" || it.status == "accepted" || it.status == "cancelled" }
    var filter by remember { mutableStateOf("all") }
    val shown = kept.filter {
        when (filter) {
            "mine" -> it.role == "initiator"
            "theirs" -> it.role == "recipient"
            "missed" -> it.status == "cancelled"
            else -> true
        }
    }
    var ready by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var cancelTarget by remember { mutableStateOf<OutingHistoryItem?>(null) }
    var unfavTarget by remember { mutableStateOf<OutingHistoryItem?>(null) }
    var reloadTick by remember { mutableStateOf(0) }
    val busy by viewModel.busy.collectAsStateWithLifecycle()
    val favorites by viewModel.favorites.collectAsStateWithLifecycle()
    LaunchedEffect(reloadTick) {
        mediaResult { viewModel.history() }
            .onSuccess {
                items = it
                failed = false
            }
            .onFailure { failed = true }
        ready = true
    }
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(mood.background)
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(horizontal = 22.dp, vertical = 8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onClose) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回", tint = mood.accent)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text("邀请记录", style = MaterialTheme.typography.headlineMedium, color = mood.accent.copy(alpha = 0.92f))
                Text("等对方回应、已经答应，和答应后取消的，会留在这里", style = MaterialTheme.typography.labelSmall, color = mood.stone)
            }
        }
        Spacer(modifier = Modifier.height(12.dp))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            listOf(
                "all" to "全部",
                "mine" to "我发起的",
                "theirs" to "我被邀请的",
                "missed" to "遗憾未成行",
            ).forEach { (key, label) ->
                val selected = filter == key
                Text(
                    label,
                    modifier = Modifier
                        .clip(RoundedCornerShape(14.dp))
                        .background(if (selected) mood.soft else mood.softSurface)
                        .clickable { filter = key }
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                    color = if (selected) Color.White else mood.stone,
                    style = MaterialTheme.typography.labelMedium,
                )
            }
        }
        when {
            !ready -> Spacer(Modifier.height(24.dp))
            failed -> Text(
                "记录暂时没加载出来",
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 48.dp),
                textAlign = TextAlign.Center,
                color = mood.stone,
            )
            shown.isEmpty() -> Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 48.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                LoverLogoPhoto(
                    modifier = Modifier.graphicsLayer { rotationZ = 12f; alpha = 0.14f },
                    size = 64.dp,
                )
                Text(
                    if (kept.isEmpty()) "还没有邀约记录" else "这个筛选下还没有记录",
                    textAlign = TextAlign.Center,
                    color = mood.stone,
                )
            }
            else -> Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(top = 12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                shown.forEach { item ->
                    val completed = item.status == "accepted" && item.completedAt != null
                    OutingHistoryCard(
                        item,
                        busy = busy,
                        onCancel = { cancelTarget = item },
                        onMakeUp = { onMakeUp(item.placeId) },
                        favorited = favorites.contains(item.placeId),
                        onToggleFavorite = {
                            if (favorites.contains(item.placeId)) unfavTarget = item else viewModel.keepFavorite(item.placeId)
                        },
                        onOpen = if (completed) {
                            {
                                if (item.mediaItemId.isNotBlank()) {
                                    onOpenMemory(item.mediaItemId)
                                } else {
                                    viewModel.makeupMemory(item.id) { memory ->
                                        if (scope.isActive && epoch == viewModel.data.value.sessionEpoch &&
                                            memory.id == item.id && items.any { it.id == item.id }
                                        ) {
                                            onOpenMakeUp(memory)
                                        }
                                    }
                                }
                            }
                        } else {
                            null
                        },
                    )
                }
                Spacer(Modifier.height(24.dp))
            }
        }
        cancelTarget?.let { target ->
            AlertDialog(
                onDismissRequest = { cancelTarget = null },
                shape = RoundedCornerShape(28.dp),
                containerColor = mood.background,
                title = { Text("取消这次邀约？") },
                text = {
                    Text(
                        if (target.status == "pending") {
                            "取消后会通知对方，这条邀约不再等待回应。"
                        } else {
                            "取消后会通知对方，这次邀约的时光草稿也会一并删除。"
                        },
                    )
                },
                confirmButton = {
                    TextButton(
                        onClick = {
                            cancelTarget = null
                            viewModel.abandon(target.id) { reloadTick++ }
                        },
                    ) { Text("取消邀约", color = mood.accent) }
                },
                dismissButton = {
                    TextButton(onClick = { cancelTarget = null }) {
                        Text("再想想", color = mood.stone)
                    }
                },
            )
        }
        unfavTarget?.let { target ->
            AlertDialog(
                onDismissRequest = { unfavTarget = null },
                shape = RoundedCornerShape(28.dp),
                containerColor = mood.background,
                title = { Text("取消喜欢这个地址？") },
                text = { Text("取消后它会从我们喜欢的地址里移除，不影响已有的邀约记录。") },
                confirmButton = {
                    TextButton(
                        onClick = {
                            unfavTarget = null
                            viewModel.dropFavorite(target.placeId)
                        },
                    ) { Text("取消喜欢", color = mood.accent) }
                },
                dismissButton = {
                    TextButton(onClick = { unfavTarget = null }) {
                        Text("先留着", color = mood.stone)
                    }
                },
            )
        }
    }
}

@Composable
private fun OutingHistoryCard(
    item: OutingHistoryItem,
    busy: Boolean,
    onCancel: () -> Unit,
    onMakeUp: () -> Unit,
    favorited: Boolean,
    onToggleFavorite: () -> Unit,
    onOpen: (() -> Unit)? = null,
) {
    val mood = LocalMood.current
    val photoUrl = item.imageUrl?.takeIf { it.isNotBlank() }
    var photoLoaded by remember(photoUrl) { mutableStateOf(false) }
    val onPhoto = photoUrl != null && photoLoaded
    val nameColor = if (onPhoto) Color.White else mood.accent
    val actionColor = if (onPhoto) Color.White.copy(alpha = 0.78f) else mood.stone
    val metaColor = if (onPhoto) Color.White.copy(alpha = 0.7f) else mood.stone
    val meetColor = if (onPhoto) Color.White.copy(alpha = 0.9f) else mood.accent
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(28.dp))
            .background(Color.White)
            .then(
                if (onOpen != null) Modifier.clickable(enabled = !busy, onClick = onOpen) else Modifier,
            ),
    ) {
        if (photoUrl != null) {
            AsyncImage(
                model = signedMediaImageRequest(LocalContext.current, photoUrl),
                contentDescription = item.placeName,
                modifier = Modifier.matchParentSize(),
                contentScale = ContentScale.Crop,
                onSuccess = { photoLoaded = true },
                onError = { photoLoaded = false },
            )
            if (onPhoto) {
                Box(
                    Modifier
                        .matchParentSize()
                        .background(
                            Brush.verticalGradient(
                                listOf(Color.Black.copy(alpha = 0.22f), Color(0xFF4A2A32).copy(alpha = 0.55f)),
                            ),
                        ),
                )
            }
        }
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 18.dp, vertical = 16.dp),
        ) {
            val (chipBg, chipFg) = when (item.status) {
                "accepted" -> mood.soft to Color.White
                "pending" -> (if (onPhoto) Color.White.copy(alpha = 0.22f) else mood.blush) to
                    (if (onPhoto) Color.White else mood.accent)
                else -> (if (onPhoto) Color.Black.copy(alpha = 0.28f) else Color(0xFFEDE7E4)) to
                    (if (onPhoto) Color.White.copy(alpha = 0.85f) else mood.stone)
            }
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    item.placeName,
                    modifier = Modifier
                        .weight(1f)
                        .basicMarquee(iterations = Int.MAX_VALUE, initialDelayMillis = 600),
                    color = nameColor,
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                )
                Text(
                    outingStatusLine(item.role, item.status, item.completedAt),
                    modifier = Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(chipBg)
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                    color = chipFg,
                    style = MaterialTheme.typography.labelMedium,
                )
            }
            if (item.area.isNotBlank()) {
                Text(
                    item.area,
                    modifier = Modifier.padding(top = 4.dp),
                    color = metaColor,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
            if (item.address.isNotBlank()) {
                Text(
                    item.address,
                    modifier = Modifier.padding(top = 2.dp),
                    color = metaColor,
                    style = MaterialTheme.typography.labelSmall,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            formatMeetAt(item.meetAt)?.let { whenText ->
                Text(
                    "见面 $whenText",
                    modifier = Modifier.padding(top = 8.dp),
                    color = meetColor,
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            Row(
                modifier = Modifier.padding(top = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    formatMeetAt(item.createdAt)?.let { "发起于 $it" } ?: "",
                    modifier = Modifier.weight(1f),
                    color = metaColor,
                    style = MaterialTheme.typography.labelSmall,
                )
                if ((item.status == "accepted" && item.completedAt == null) ||
                    (item.status == "pending" && item.role == "initiator")
                ) {
                    TextButton(
                        onClick = onCancel,
                        enabled = !busy,
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                    ) {
                        Text("取消邀约", color = actionColor, style = MaterialTheme.typography.labelLarge)
                    }
                }
                if (item.status == "cancelled") {
                    TextButton(
                        onClick = onMakeUp,
                        enabled = !busy,
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                    ) {
                        Text(
                            "我们去把遗憾补上吧",
                            color = if (onPhoto) Color.White else mood.accent,
                            style = MaterialTheme.typography.labelLarge,
                        )
                    }
                }
                if (item.status == "accepted" && item.completedAt != null) {
                    Text(
                        if (item.mediaItemId.isNotBlank()) "查看时光 ›" else "补记时光 ›",
                        modifier = Modifier.padding(end = 4.dp),
                        color = actionColor,
                        style = MaterialTheme.typography.labelSmall,
                    )
                }
                if (item.status == "accepted" && item.completedAt != null && item.placeId.isNotBlank()) {
                    IconButton(
                        onClick = onToggleFavorite,
                        enabled = !busy,
                        modifier = Modifier.size(32.dp),
                    ) {
                        Icon(
                            if (favorited) Icons.Rounded.Favorite else Icons.Rounded.FavoriteBorder,
                            contentDescription = if (favorited) "取消喜欢" else "收进喜欢",
                            tint = if (favorited) {
                                if (onPhoto) Color.White else mood.soft
                            } else {
                                actionColor
                            },
                            modifier = Modifier.size(20.dp),
                        )
                    }
                }
            }
            if (item.status == "cancelled") {
                formatMeetAt(item.resolvedAt)?.let { whenText ->
                    Text(
                        "取消于 $whenText",
                        modifier = Modifier.padding(top = 4.dp),
                        color = metaColor,
                        style = MaterialTheme.typography.labelSmall,
                    )
                }
            }
        }
    }
}

private fun outingStatusLine(role: String, status: String, completedAt: String? = null): String = when (status) {
    "pending" -> if (role == "initiator") "等对方回应" else "等你回应"
    "accepted" -> when {
        !completedAt.isNullOrBlank() -> "已完成"
        role == "initiator" -> "对方答应了"
        else -> "你答应了"
    }
    "declined" -> if (role == "initiator") "对方下次再说" else "你说了下次再说"
    "cancelled" -> "很遗憾，我们这次没有成行"
    else -> ""
}
