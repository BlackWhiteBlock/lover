package com.lover.app.core.push

import android.content.Context
import android.util.Log
import com.huawei.hms.aaid.HmsInstanceId
import com.huawei.hms.push.HmsMessageService
import com.lover.app.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

object HuaweiPush {
    private const val TAG = "LoverPush"

    suspend fun token(context: Context): String {
        val appId = BuildConfig.HUAWEI_APP_ID
        if (appId.isBlank()) {
            Log.i(TAG, "未配置 HUAWEI_APP_ID，跳过华为推送")
            return ""
        }
        return withContext(Dispatchers.IO) {
            try {
                HmsInstanceId.getInstance(context).getToken(appId, "HCM").orEmpty()
            } catch (error: Exception) {
                Log.i(TAG, "华为 token 失败 ${error.message}")
                ""
            }
        }
    }
}

class HuaweiPushService : HmsMessageService() {
    override fun onNewToken(token: String?) {
        if (!token.isNullOrBlank()) LoverPush.accept("huawei", token)
    }
}
