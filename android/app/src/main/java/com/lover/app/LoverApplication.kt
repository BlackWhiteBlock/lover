package com.lover.app

import android.app.Application
import android.content.Context
import coil.ImageLoader
import coil.ImageLoaderFactory
import coil.disk.DiskCache
import coil.memory.MemoryCache
import com.lover.app.core.network.OkHttpClients
import com.lover.app.core.privacy.PrivacyConsentStore
import com.lover.app.core.push.LoverPush
import dagger.hilt.android.HiltAndroidApp
import java.util.concurrent.atomic.AtomicBoolean
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

@HiltAndroidApp
class LoverApplication : Application(), ImageLoaderFactory {
    override fun onCreate() {
        super.onCreate()
        startAfterPrivacyConsent(this)
    }

    companion object {
        private val started = AtomicBoolean(false)

        /** 用户同意隐私政策后才初始化厂商推送。未同意时直接返回。 */
        fun startAfterPrivacyConsent(context: Context) {
            val app = context.applicationContext
            if (!PrivacyConsentStore.accepted(app)) return
            if (!started.compareAndSet(false, true)) return
            // 厂商 SDK 仍在应用主线程初始化；渠道查询和逐个更新不阻塞首屏。
            LoverPush.prepare(app)
            CoroutineScope(Dispatchers.IO).launch {
                LoverPush.disableBadges(app)
            }
        }
    }

    override fun newImageLoader(): ImageLoader =
        ImageLoader.Builder(this)
            .okHttpClient { OkHttpClients.mediaBuilder().build() }
            .memoryCache {
                MemoryCache.Builder(this)
                    .maxSizePercent(0.25)
                    .build()
            }
            .diskCache {
                DiskCache.Builder()
                    .directory(cacheDir.resolve("coil_image_cache"))
                    .maxSizeBytes(128L * 1024 * 1024)
                    .build()
            }
            .crossfade(true)
            .build()
}
