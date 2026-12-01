package com.lover.app.core.push

import android.content.Context
import cn.jpush.android.api.JPushInterface
import com.lover.app.BuildConfig
import kotlinx.coroutines.delay

/** 登录之后才初始化极光，并把 RegistrationID 交给后端。 */
object LoverPush {
    private const val PREF = "lover_push"
    private const val KEY = "registration_id"

    fun ensureInit(context: Context) {
        val app = context.applicationContext
        JPushInterface.setDebugMode(BuildConfig.DEBUG)
        JPushInterface.init(app)
    }

    suspend fun registrationId(context: Context): String {
        ensureInit(context)
        val app = context.applicationContext
        repeat(8) {
            val id = JPushInterface.getRegistrationID(app)
            if (!id.isNullOrBlank()) {
                save(app, id)
                return id
            }
            delay(400)
        }
        return savedId(app)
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
