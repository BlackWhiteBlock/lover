package com.lover.app.core.push

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.util.Log
import com.lover.app.BuildConfig
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeoutOrNull

data class PushToken(val id: String, val vendor: String)

/**
 * 登录之后按手机品牌向对应厂商注册，并把 token 交给后端。
 * 三星、魅族和没有厂商通道的原生安卓不登记，被杀进程后没有离线推送。
 */
object LoverPush {
    private const val TAG = "LoverPush"
    private const val PREF = "lover_push"
    private const val KEY_ID = "registration_id"
    private const val KEY_VENDOR = "vendor"

    @Volatile
    private var waiting: CompletableDeferred<String>? = null

    fun prepare(context: Context) {
        val app = context.applicationContext
        disableBadges(app)
        when (vendor()) {
            "honor" -> if (BuildConfig.HONOR_APP_ID.isNotBlank()) HonorPush.init(app)
            "oppo" -> if (BuildConfig.OPPO_APP_KEY.isNotBlank()) OppoPush.init(app)
            "vivo" -> if (BuildConfig.VIVO_APP_ID.isNotBlank()) VivoPush.init(app)
        }
    }

    /**
     * 通知只进通知栏，桌面图标不显示数字角标。
     * 渠道创建后只有重建同 id 才能关掉角标，所以通知到达时还会再关一次。
     */
    fun disableBadges(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        for (channel in manager.notificationChannels) {
            val muted = NotificationChannel(channel.id, channel.name, channel.importance)
            muted.setShowBadge(false)
            manager.createNotificationChannel(muted)
        }
    }

    suspend fun registration(context: Context): PushToken? {
        val app = context.applicationContext
        val vendor = vendor()
        if (vendor == null) {
            Log.i(TAG, "这台手机没有对应的厂商推送")
            return null
        }
        val token = fetch(app, vendor)
        if (token.isBlank()) {
            Log.i(TAG, "$vendor 没有拿到 token，未向服务器登记")
            return null
        }
        save(app, token, vendor)
        Log.i(TAG, "$vendor token 长度 ${token.length}")
        return PushToken(token, vendor)
    }

    fun savedId(context: Context): String = saved(context)?.id.orEmpty()

    fun saved(context: Context): PushToken? {
        val prefs = context.applicationContext.getSharedPreferences(PREF, Context.MODE_PRIVATE)
        val id = prefs.getString(KEY_ID, "").orEmpty()
        val vendor = prefs.getString(KEY_VENDOR, "").orEmpty()
        if (id.isBlank() || vendor.isBlank()) return null
        return PushToken(id, vendor)
    }

    fun accept(vendor: String, token: String) {
        if (token.isBlank()) return
        waiting?.takeIf { !it.isCompleted }?.complete(token)
        Log.i(TAG, "$vendor 回调 token 长度 ${token.length}")
    }

    fun vendor(): String? {
        val name = "${Build.MANUFACTURER} ${Build.BRAND}".lowercase()
        return when {
            name.contains("honor") -> "honor"
            name.contains("huawei") -> "huawei"
            name.contains("xiaomi") || name.contains("redmi") || name.contains("poco") -> "xiaomi"
            name.contains("oppo") || name.contains("oneplus") || name.contains("realme") -> "oppo"
            name.contains("vivo") || name.contains("iqoo") -> "vivo"
            else -> null
        }
    }

    private suspend fun fetch(context: Context, vendor: String): String {
        val deferred = CompletableDeferred<String>()
        waiting = deferred
        try {
            val immediate = when (vendor) {
                "huawei" -> HuaweiPush.token(context)
                "honor" -> HonorPush.token(context)
                "xiaomi" -> XiaomiPush.register(context)
                "oppo" -> OppoPush.register(context)
                "vivo" -> VivoPush.register(context)
                else -> ""
            }
            if (immediate.isNotBlank()) return immediate
            val fromCallback = withTimeoutOrNull(12_000) { deferred.await() }.orEmpty()
            if (fromCallback.isNotBlank()) return fromCallback
            return poll(vendor, context)
        } finally {
            if (waiting === deferred) waiting = null
        }
    }

    private suspend fun poll(vendor: String, context: Context): String {
        repeat(8) {
            val id = when (vendor) {
                "xiaomi" -> XiaomiPush.currentId(context)
                "oppo" -> OppoPush.currentId()
                else -> ""
            }
            if (id.isNotBlank()) return id
            delay(400)
        }
        return ""
    }

    private fun save(context: Context, id: String, vendor: String) {
        context.getSharedPreferences(PREF, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_ID, id)
            .putString(KEY_VENDOR, vendor)
            .apply()
    }
}
