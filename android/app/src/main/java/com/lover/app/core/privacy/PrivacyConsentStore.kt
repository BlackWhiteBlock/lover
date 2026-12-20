package com.lover.app.core.privacy

import android.content.Context

/**
 * 首次运行的隐私同意。版本升高后会再弹一次，用来覆盖隐私政策的实质变更。
 */
object PrivacyConsentStore {
    const val CURRENT_VERSION = 1

    private const val PREF = "lover_privacy"
    private const val KEY_VERSION = "accepted_version"

    fun needsPrompt(acceptedVersion: Int, currentVersion: Int = CURRENT_VERSION): Boolean =
        acceptedVersion < currentVersion

    fun accepted(context: Context): Boolean =
        !needsPrompt(storedVersion(context))

    fun accept(context: Context) {
        context.applicationContext
            .getSharedPreferences(PREF, Context.MODE_PRIVATE)
            .edit()
            .putInt(KEY_VERSION, CURRENT_VERSION)
            .apply()
    }

    private fun storedVersion(context: Context): Int =
        context.applicationContext
            .getSharedPreferences(PREF, Context.MODE_PRIVATE)
            .getInt(KEY_VERSION, 0)
}
