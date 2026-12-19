package com.lover.app

import android.app.Application
import coil.ImageLoader
import coil.ImageLoaderFactory
import coil.disk.DiskCache
import coil.memory.MemoryCache
import com.lover.app.core.network.OkHttpClients
import com.lover.app.core.push.LoverPush
import dagger.hilt.android.HiltAndroidApp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

@HiltAndroidApp
class LoverApplication : Application(), ImageLoaderFactory {
    override fun onCreate() {
        super.onCreate()
        // 厂商 SDK 仍在应用主线程初始化；渠道查询和逐个更新不阻塞首屏。
        LoverPush.prepare(this)
        CoroutineScope(Dispatchers.IO).launch {
            LoverPush.disableBadges(this@LoverApplication)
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
