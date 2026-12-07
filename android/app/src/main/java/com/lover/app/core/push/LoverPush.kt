package com.lover.app.core.push

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.util.Log
import cn.jpush.android.api.JPushInterface
import com.lover.app.BuildConfig
import kotlinx.coroutines.delay

/** 登录之后才初始化极光，并把 RegistrationID 交给后端。 */
object LoverPush {
    private const val TAG = "LoverPush"
    private const val PREF = "lover_push"
    private const val KEY = "registration_id"

    fun ensureInit(context: Context) {
        val app = context.applicationContext
        JPushInterface.setDebugMode(BuildConfig.DEBUG)
        JPushInterface.init(app)
        disableBadges(app)
    }

    /**
     * 产品要求：通知只进通知栏，桌面图标不显示数字角标。
     * 极光渠道在 init 后才创建，所以通知到达时（LoverPushReceiver）还会再关一次。
     * 小米等 ROM 不论推送是否带 badge 都默认 +1，只能靠渠道开关压掉。
     */
    fun disableBadges(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        for (channel in manager.notificationChannels) {
            // 渠道创建后只有 name/description/badge 可改，同 id 重建即可关掉角标。
            val muted = NotificationChannel(channel.id, channel.name, channel.importance)
            muted.setShowBadge(false)
            manager.createNotificationChannel(muted)
        }
    }

    suspend fun registrationId(context: Context): String {
        ensureInit(context)
        val app = context.applicationContext
        repeat(30) {
            val id = JPushInterface.getRegistrationID(app)
            if (!id.isNullOrBlank()) {
                save(app, id)
                Log.i(TAG, "拿到 RegistrationID，长度 ${id.length}")
                return id
            }
            delay(500)
        }
        val saved = savedId(app)
        if (saved.isBlank()) Log.i(TAG, "15 秒内没有 RegistrationID，未向服务器登记")
        return saved
    }

    fun savedId(context: Context): String =
        context.applicationContext
            .getSharedPreferences(PREF, Context.MODE_PRIVATE)
            .getString(KEY, "")
            .orEmpty()

    private fun save(context: Context, id: String) {
        context.applicationContext
            .getSharedPreferences(PREF, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY, id)
            .apply()
    }
}
