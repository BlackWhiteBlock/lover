package com.lover.app.core.push

import android.content.Context
import android.util.Log
import com.hihonor.push.sdk.HonorMessageService
import com.hihonor.push.sdk.HonorPushCallback
import com.hihonor.push.sdk.HonorPushClient
import com.lover.app.BuildConfig
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

object HonorPush {
    private const val TAG = "LoverPush"

    fun init(context: Context) {
        try {
            HonorPushClient.getInstance().init(context.applicationContext, false)
        } catch (error: Exception) {
            Log.i(TAG, "荣耀初始化失败 ${error.message}")
        }
    }

    suspend fun token(context: Context): String {
        if (BuildConfig.HONOR_APP_ID.isBlank()) {
            Log.i(TAG, "未配置 HONOR_APP_ID，跳过荣耀推送")
            return ""
        }
        val app = context.applicationContext
        if (!HonorPushClient.getInstance().checkSupportHonorPush(app)) {
            Log.i(TAG, "这台荣耀手机不支持荣耀推送")
            return ""
        }
        init(app)
        return suspendCancellableCoroutine { cont ->
            HonorPushClient.getInstance().getPushToken(object : HonorPushCallback<String> {
                override fun onSuccess(token: String?) {
                    if (cont.isActive) cont.resume(token.orEmpty())
                }

                override fun onFailure(code: Int, message: String?) {
                    Log.i(TAG, "荣耀 token 失败 $code $message")
                    if (cont.isActive) cont.resume("")
                }
            })
        }
    }
}

class HonorPushService : HonorMessageService() {
    override fun onNewToken(token: String?) {
        if (!token.isNullOrBlank()) LoverPush.accept("honor", token)
    }
}
