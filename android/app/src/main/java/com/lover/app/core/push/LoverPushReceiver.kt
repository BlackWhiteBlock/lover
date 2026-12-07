package com.lover.app.core.push

import android.content.Context
import android.os.Handler
import android.os.Looper
import cn.jpush.android.api.NotificationMessage
import cn.jpush.android.service.JPushMessageReceiver

/** 极光把通知送进前台时，交给正在显示的页面滑出顶部提示。 */
class LoverPushReceiver : JPushMessageReceiver() {
    override fun onNotifyMessageArrived(context: Context, message: NotificationMessage) {
        // 此时极光通知渠道一定已创建，补关一次桌面角标。
        LoverPush.disableBadges(context)
        PushAlerts.deliver(message.notificationContent)
    }
}

object PushAlerts {
    private val main = Handler(Looper.getMainLooper())
    private var pending: String? = null
    var onAlert: ((String) -> Unit)? = null
        set(value) {
            field = value
            val text = pending
            pending = null
            if (value != null && !text.isNullOrBlank()) value(text)
        }

    fun deliver(text: String?) {
        val alert = text?.trim().orEmpty()
        if (alert.isEmpty()) return
        main.post {
            val listener = onAlert
            if (listener == null) pending = alert else listener(alert)
        }
    }
}
