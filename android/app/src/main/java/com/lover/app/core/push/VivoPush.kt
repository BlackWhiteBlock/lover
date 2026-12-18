package com.lover.app.core.push

import android.content.Context
import android.util.Log
import com.lover.app.BuildConfig
import com.vivo.push.IPushActionListener
import com.vivo.push.PushClient
import com.vivo.push.PushConfig
import com.vivo.push.listener.IPushQueryActionListener
import com.vivo.push.sdk.OpenClientPushMessageReceiver

object VivoPush {
    private const val TAG = "LoverPush"

    fun init(context: Context) {
        val app = context.applicationContext
        try {
            PushClient.getInstance(app).initialize(
                PushConfig.Builder().agreePrivacyStatement(true).build(),
            )
        } catch (error: Exception) {
            Log.i(TAG, "vivo 初始化失败 ${error.message}")
        }
    }

    fun register(context: Context): String {
        if (BuildConfig.VIVO_APP_ID.isBlank() || BuildConfig.VIVO_APP_KEY.isBlank()) {
            Log.i(TAG, "未配置 VIVO_APP_ID 或 VIVO_APP_KEY，跳过 vivo 推送")
            return ""
        }
        val app = context.applicationContext
        return try {
            val client = PushClient.getInstance(app)
            if (!client.isSupport) {
                Log.i(TAG, "这台手机不支持 vivo 推送")
                return ""
            }
            init(app)
            client.turnOnPush(IPushActionListener { state ->
                if (state != 0) {
                    Log.i(TAG, "vivo 打开推送失败 $state")
                    return@IPushActionListener
                }
                client.getRegId(object : IPushQueryActionListener {
                    override fun onSuccess(regId: String?) {
                        if (!regId.isNullOrBlank()) LoverPush.accept("vivo", regId)
                    }

                    override fun onFail(errorCode: Int?) {
                        Log.i(TAG, "vivo token 失败 $errorCode")
                    }
                })
            })
            ""
        } catch (error: Exception) {
            Log.i(TAG, "vivo 注册失败 ${error.message}")
            ""
        }
    }
}

class VivoPushReceiver : OpenClientPushMessageReceiver() {
    override fun onReceiveRegId(context: Context, regId: String?) {
        if (!regId.isNullOrBlank()) LoverPush.accept("vivo", regId)
    }
}
