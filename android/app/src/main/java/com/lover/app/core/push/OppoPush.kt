package com.lover.app.core.push

import android.content.Context
import android.util.Log
import com.heytap.msp.push.HeytapPushManager
import com.heytap.msp.push.callback.ICallBackResultService
import com.lover.app.BuildConfig

object OppoPush {
    private const val TAG = "LoverPush"

    fun init(context: Context) {
        try {
            HeytapPushManager.init(context.applicationContext, BuildConfig.DEBUG)
        } catch (error: Exception) {
            Log.i(TAG, "OPPO 初始化失败 ${error.message}")
        }
    }

    fun register(context: Context): String {
        val appKey = BuildConfig.OPPO_APP_KEY
        val appSecret = BuildConfig.OPPO_APP_SECRET
        if (appKey.isBlank() || appSecret.isBlank()) {
            Log.i(TAG, "未配置 OPPO_APP_KEY 或 OPPO_APP_SECRET，跳过 OPPO 推送")
            return ""
        }
        val app = context.applicationContext
        return try {
            init(app)
            if (!HeytapPushManager.isSupportPush(app)) {
                Log.i(TAG, "这台手机不支持 OPPO 推送")
                return ""
            }
            HeytapPushManager.register(app, appKey, appSecret, OppoCallback)
            currentId()
        } catch (error: Exception) {
            Log.i(TAG, "OPPO 注册失败 ${error.message}")
            ""
        }
    }

    fun currentId(): String =
        try {
            HeytapPushManager.getRegisterID().orEmpty()
        } catch (_: Exception) {
            ""
        }
}

private object OppoCallback : ICallBackResultService {
    override fun onRegister(code: Int, registerId: String?, packageName: String?, miniProgramPkg: String?) {
        if (code == 0 && !registerId.isNullOrBlank()) {
            LoverPush.accept("oppo", registerId)
            return
        }
        Log.i("LoverPush", "OPPO 注册结果 $code")
    }

    override fun onUnRegister(code: Int, packageName: String?, miniProgramPkg: String?) = Unit

    override fun onSetPushTime(code: Int, message: String?) = Unit

    override fun onGetPushStatus(code: Int, status: Int) = Unit

    override fun onGetNotificationStatus(code: Int, status: Int) = Unit

    override fun onError(code: Int, message: String?, packageName: String?, miniProgramPkg: String?) {
        Log.i("LoverPush", "OPPO $code $message")
    }
}
