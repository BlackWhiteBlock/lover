package com.lover.app.core.push

import android.content.Context
import android.util.Log
import com.lover.app.BuildConfig
import com.xiaomi.mipush.sdk.MiPushClient
import com.xiaomi.mipush.sdk.MiPushCommandMessage
import com.xiaomi.mipush.sdk.MiPushMessage
import com.xiaomi.mipush.sdk.PushMessageReceiver

object XiaomiPush {
    private const val TAG = "LoverPush"

    fun register(context: Context): String {
        val appId = BuildConfig.XIAOMI_APP_ID
        val appKey = BuildConfig.XIAOMI_APP_KEY
        if (appId.isBlank() || appKey.isBlank()) {
            Log.i(TAG, "未配置 XIAOMI_APP_ID 或 XIAOMI_APP_KEY，跳过小米推送")
            return ""
        }
        return pushCall("小米注册") {
            MiPushClient.registerPush(context.applicationContext, appId, appKey)
            currentId(context)
        }.orEmpty()
    }

    fun currentId(context: Context): String =
        pushCall("小米获取推送标识") {
            MiPushClient.getRegId(context.applicationContext).orEmpty()
        }.orEmpty()
}

class XiaomiPushReceiver : PushMessageReceiver() {
    override fun onReceiveRegisterResult(context: Context, message: MiPushCommandMessage) {
        if (message.command != MiPushClient.COMMAND_REGISTER || message.resultCode != 0L) {
            Log.i("LoverPush", "小米注册结果 ${message.resultCode} ${message.reason}")
            return
        }
        val token = message.commandArguments?.firstOrNull().orEmpty()
        if (token.isNotBlank()) LoverPush.accept("xiaomi", token)
    }

    override fun onNotificationMessageArrived(context: Context, message: MiPushMessage) {
        LoverPush.disableBadges(context)
        LoverPush.notifyArrived()
    }

    override fun onNotificationMessageClicked(context: Context, message: MiPushMessage) {
        LoverPush.notifyArrived(message.extra?.get("target"))
    }
}
