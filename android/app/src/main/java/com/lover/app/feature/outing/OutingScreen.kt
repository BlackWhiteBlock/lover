package com.lover.app.feature.outing

import android.Manifest
import android.content.Context
import android.location.Geocoder
import android.location.LocationManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lover.app.core.design.LocalMood
import com.lover.app.core.design.LoverDateField
import com.lover.app.core.design.SoftTextField
import com.lover.app.core.media.PickGalleryImageAndVideoMultiple
import com.lover.app.core.model.OutingInvite
import com.lover.app.core.model.OutingPlace
import java.util.Locale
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
    val busy by viewModel.busy.collectAsStateWithLifecycle()
    val cityNote by viewModel.cityNote.collectAsStateWithLifecycle()
    val invite = state.currentOuting?.takeIf { it.status == "pending" }
    var drawn by remember { mutableStateOf<String?>(null) }
    val drawnPlace = places.firstOrNull { it.id == drawn }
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

    LaunchedEffect(Unit) { viewModel.load() }

    val mood = LocalMood.current
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(mood.background)
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 22.dp, vertical = 12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onClose) {
                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回", tint = mood.accent)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text("去哪儿玩", style = MaterialTheme.typography.headlineMedium, color = mood.accent.copy(alpha = 0.92f))
                Text("WHERE NEXT", style = MaterialTheme.typography.labelSmall, color = mood.stone)
            }
        }
        Spacer(modifier = Modifier.height(8.dp))
        Text("南京", style = MaterialTheme.typography.labelMedium, color = mood.stone)
        TextButton(onClick = {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ) == android.content.pm.PackageManager.PERMISSION_GRANTED
            if (granted) checkCity()
            else permission.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
        }) { Text("使用当前位置", color = mood.stone) }
        if (!cityNote.isNullOrBlank()) {
            Text(cityNote.orEmpty(), color = mood.stone, style = MaterialTheme.typography.bodySmall)
        }
        Spacer(modifier = Modifier.height(8.dp))
        when {
            invite == null -> DrawStage(
                place = drawnPlace,
                busy = busy,
                enabled = places.isNotEmpty() && !busy,
                onDraw = {
                    drawn = pickPlace(places, drawn)?.id
                },
                onInvite = {
                    val id = drawnPlace?.id ?: return@DrawStage
                    viewModel.invite(id)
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
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 22.dp, vertical = 12.dp),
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
    busy: Boolean,
    enabled: Boolean,
    onDraw: () -> Unit,
    onInvite: () -> Unit,
) {
    PlaceCard(place = place, idle = "今天去哪儿")
    Spacer(modifier = Modifier.height(18.dp))
    if (place == null) {
        RoseButton("去哪儿玩", enabled = enabled, onClick = onDraw)
    } else {
        RoseButton("邀请 TA", enabled = !busy, onClick = onInvite)
        TextButton(onClick = onDraw, enabled = !busy, modifier = Modifier.fillMaxWidth()) {
            Text("换一个", color = LocalMood.current.stone)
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
private fun PlaceCard(place: OutingPlace?, idle: String) {
    val mood = LocalMood.current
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
                .clip(RoundedCornerShape(34.dp))
                .background(Brush.linearGradient(listOf(mood.blush, mood.peach.copy(alpha = 0.7f)))),
            contentAlignment = Alignment.Center,
        ) {
            if (place == null) {
                Text(idle, style = MaterialTheme.typography.headlineMedium, color = mood.accent.copy(alpha = 0.92f))
            } else {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.padding(28.dp),
                ) {
                    Text(place.name, style = MaterialTheme.typography.headlineMedium, color = mood.accent, textAlign = TextAlign.Center)
                    Spacer(modifier = Modifier.height(10.dp))
                    Text(place.blurb, color = mood.stone, textAlign = TextAlign.Center, style = MaterialTheme.typography.bodyLarge)
                    Spacer(modifier = Modifier.height(8.dp))
                    Text(place.area, color = mood.stone.copy(alpha = 0.8f), style = MaterialTheme.typography.labelSmall)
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
