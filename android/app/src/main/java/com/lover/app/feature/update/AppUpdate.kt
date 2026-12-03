package com.lover.app.feature.update

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import com.lover.app.BuildConfig
import com.lover.app.core.design.LocalMood
import com.lover.app.core.network.OkHttpClients
import java.io.File
import java.security.MessageDigest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONObject

private data class AppOffer(
    val force: Boolean,
    val versionName: String,
    val versionCode: Int,
    val notes: String,
    val downloadUrl: String,
    val fileSize: Long,
    val sha256: String,
    val storeUrl: String,
)

private object UpdatePrompt {
    var dismissedCode: Int = -1
}

@Composable
fun AppUpdateHost() {
    if (BuildConfig.DEBUG) return
    val context = LocalContext.current
    val mood = LocalMood.current
    val scope = rememberCoroutineScope()
    var offer by remember { mutableStateOf<AppOffer?>(null) }
    var visible by remember { mutableStateOf(false) }
    var progress by remember { mutableIntStateOf(-1) }
    var error by remember { mutableStateOf("") }
    var downloaded by remember { mutableStateOf<File?>(null) }
    var busy by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        val found = runCatching { fetchOffer() }.getOrNull() ?: return@LaunchedEffect
        if (!found.force && found.versionCode == UpdatePrompt.dismissedCode) return@LaunchedEffect
        offer = found
        visible = true
    }

    val current = offer
    if (!visible || current == null) return
    BackHandler(enabled = current.force || busy) { }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(mood.accent.copy(alpha = 0.28f)),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Column(
            modifier = Modifier
                .padding(horizontal = 28.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(28.dp))
                .background(mood.background)
                .padding(horizontal = 22.dp, vertical = 24.dp),
        ) {
            Text("发现新版本", color = mood.accent, fontSize = 22.sp, fontWeight = FontWeight.Medium)
            Text(
                current.versionName,
                modifier = Modifier.padding(top = 6.dp),
                color = mood.soft,
                fontSize = 16.sp,
            )
            if (current.notes.isNotBlank()) {
                Text(
                    current.notes,
                    modifier = Modifier.padding(top = 12.dp),
                    color = mood.stone,
                    fontSize = 15.sp,
                    lineHeight = 22.sp,
                )
            }
            if (progress >= 0) {
                Spacer(modifier = Modifier.height(16.dp))
                LinearProgressIndicator(
                    progress = { progress / 100f },
                    modifier = Modifier.fillMaxWidth(),
                    color = mood.soft,
                    trackColor = mood.blush,
                )
                Text(
                    if (progress >= 100) "正在打开安装" else "正在下载 $progress%",
                    modifier = Modifier.padding(top = 8.dp),
                    color = mood.stone,
                    fontSize = 13.sp,
                )
            }
            if (error.isNotBlank()) {
                Text(
                    error,
                    modifier = Modifier.padding(top = 12.dp),
                    color = mood.accent,
                    fontSize = 14.sp,
                )
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 18.dp),
                horizontalArrangement = Arrangement.End,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (!current.force && progress < 0) {
                    TextButton(onClick = {
                        UpdatePrompt.dismissedCode = current.versionCode
                        visible = false
                    }) {
                        Text("稍后再说", color = mood.stone)
                    }
                    Spacer(modifier = Modifier.width(8.dp))
                }
                TextButton(
                    enabled = !busy,
                    onClick = {
                        scope.launch {
                            busy = true
                            error = ""
                            val ready = downloaded
                            if (ready != null) {
                                error = installOrAsk(context, ready).orEmpty()
                                busy = false
                                return@launch
                            }
                            val latest = runCatching { fetchOffer() }.getOrNull() ?: current
                            if (latest.downloadUrl.isBlank()) {
                                openStore(context, latest.storeUrl)
                                busy = false
                                if (!latest.force) visible = false
                                return@launch
                            }
                            progress = 0
                            val file = runCatching {
                                downloadPackage(context, latest) { progress = it }
                            }
                            progress = -1
                            file.onSuccess {
                                downloaded = it
                                error = installOrAsk(context, it).orEmpty()
                            }.onFailure {
                                error = it.message ?: "下载失败，请稍后再试"
                            }
                            busy = false
                        }
                    },
                ) {
                    Text(if (downloaded != null) "继续安装" else "立即更新", color = mood.soft, fontSize = 16.sp)
                }
            }
        }
    }
}

private suspend fun fetchOffer(): AppOffer? = withContext(Dispatchers.IO) {
    val url = BuildConfig.API_BASE_URL.trimEnd('/') +
        "/api/app-version?platform=android&versionCode=${BuildConfig.VERSION_CODE}"
    val client = OkHttpClients.builder().build()
    val response = client.newCall(Request.Builder().url(url).build()).execute()
    response.use {
        if (!it.isSuccessful) return@withContext null
        val json = JSONObject(it.body?.string().orEmpty())
        if (!json.optBoolean("update")) return@withContext null
        AppOffer(
            force = json.optBoolean("force"),
            versionName = json.optString("versionName"),
            versionCode = json.optInt("versionCode"),
            notes = json.optString("notes"),
            downloadUrl = json.optString("downloadUrl"),
            fileSize = json.optLong("fileSize"),
            sha256 = json.optString("sha256"),
            storeUrl = json.optString("storeUrl"),
        )
    }
}

private suspend fun downloadPackage(context: Context, offer: AppOffer, onProgress: (Int) -> Unit): File =
    withContext(Dispatchers.IO) {
        val client = OkHttpClients.mediaBuilder()
            .readTimeout(5, java.util.concurrent.TimeUnit.MINUTES)
            .build()
        val response = client.newCall(Request.Builder().url(offer.downloadUrl).build()).execute()
        if (!response.isSuccessful) {
            response.close()
            error("下载失败")
        }
        val body = response.body ?: error("下载失败")
        val dir = File(context.cacheDir, "update").apply { mkdirs() }
        val file = File(dir, "lover-update.apk")
        val digest = MessageDigest.getInstance("SHA-256")
        var read = 0L
        body.byteStream().use { input ->
            file.outputStream().use { output ->
                val buffer = ByteArray(16 * 1024)
                while (true) {
                    val count = input.read(buffer)
                    if (count < 0) break
                    output.write(buffer, 0, count)
                    digest.update(buffer, 0, count)
                    read += count
                    val total = when {
                        offer.fileSize > 0 -> offer.fileSize
                        body.contentLength() > 0 -> body.contentLength()
                        else -> 0L
                    }
                    if (total > 0) onProgress((read * 100 / total).toInt().coerceIn(0, 99))
                }
            }
        }
        response.close()
        val actual = digest.digest().joinToString("") { "%02x".format(it) }
        if (!actual.equals(offer.sha256, ignoreCase = true)) {
            file.delete()
            error("安装包校验失败")
        }
        onProgress(100)
        file
    }

private fun installOrAsk(context: Context, file: File): String? {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
        !context.packageManager.canRequestPackageInstalls()
    ) {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${context.packageName}"),
        )
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return "请允许安装应用，回来后点继续安装"
    }
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
    val intent = Intent(Intent.ACTION_VIEW)
        .setDataAndType(uri, "application/vnd.android.package-archive")
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
    context.startActivity(intent)
    return null
}

private fun openStore(context: Context, url: String) {
    if (!url.startsWith("https://")) return
    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
