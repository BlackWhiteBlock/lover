package com.lover.app

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lover.app.core.design.LoverNoticeHost
import com.lover.app.core.design.LoverTheme
import com.lover.app.core.design.ThemeTransitionOverlay
import com.lover.app.core.notice.NoticeStore
import com.lover.app.core.privacy.PrivacyConsentStore
import com.lover.app.feature.auth.AuthScreen
import com.lover.app.feature.auth.AuthViewModel
import com.lover.app.feature.main.MainScreen
import com.lover.app.feature.main.MainViewModel
import com.lover.app.feature.onboarding.OnboardingScreen
import com.lover.app.feature.onboarding.OnboardingViewModel
import com.lover.app.feature.privacy.PrivacyConsentScreen
import com.lover.app.feature.splash.SplashScreen
import com.lover.app.feature.update.AppUpdateHost
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject
import kotlinx.coroutines.CancellationException

@AndroidEntryPoint
class MainActivity : ComponentActivity() {
    @Inject lateinit var noticeStore: NoticeStore

    private val notificationPermission = registerForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        com.lover.app.core.push.LoverPush.notifyArrived(
            com.lover.app.core.push.LoverPush.extractTarget(intent),
        )
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val systemSplash = installSplashScreen()
        systemSplash.setKeepOnScreenCondition { false }
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            var splashDone by rememberSaveable { mutableStateOf(false) }
            var privacyAccepted by remember {
                mutableStateOf(PrivacyConsentStore.accepted(this@MainActivity))
            }

            if (!privacyAccepted) {
                LoverTheme(soloMode = false) {
                    Surface(modifier = Modifier.fillMaxSize()) {
                        Box(modifier = Modifier.fillMaxSize()) {
                            if (!splashDone) {
                                SplashScreen(onComplete = { splashDone = true })
                            } else {
                                PrivacyConsentScreen(
                                    onAgree = {
                                        PrivacyConsentStore.accept(this@MainActivity)
                                        LoverApplication.startAfterPrivacyConsent(this@MainActivity)
                                        privacyAccepted = true
                                    },
                                    onDisagree = { finishAffinity() },
                                )
                            }
                        }
                    }
                }
            } else {
                LoverSessionRoot(
                    splashDone = splashDone,
                    onSplashComplete = { splashDone = true },
                    noticeStore = noticeStore,
                    requestNotificationPermission = ::requestNotificationPermission,
                )
            }
        }
    }

    private fun requestNotificationPermission() {
        if (!PrivacyConsentStore.accepted(this)) return
        if (Build.VERSION.SDK_INT < 33) return
        try {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
            ) {
                notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: Exception) {
            Log.i("LoverPush", "通知权限请求不可用", error)
        }
    }
}

@Composable
private fun LoverSessionRoot(
    splashDone: Boolean,
    onSplashComplete: () -> Unit,
    noticeStore: NoticeStore,
    requestNotificationPermission: () -> Unit,
) {
    val mainViewModel: MainViewModel = hiltViewModel()
    val state by mainViewModel.data.collectAsStateWithLifecycle()
    val restoreComplete by mainViewModel.restoreComplete.collectAsStateWithLifecycle()

    var revealVisible by remember { mutableStateOf(false) }
    var revealLinkId by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(mainViewModel) {
        mainViewModel.coupleRevealEvent.collect { linkId ->
            revealLinkId = linkId
            revealVisible = true
        }
    }

    LaunchedEffect(mainViewModel) {
        com.lover.app.core.push.LoverPush.notifications.collect { target ->
            when (target) {
                "timeline" -> mainViewModel.selectTab(com.lover.app.feature.main.MainTab.TIMELINE)
                "letters" -> mainViewModel.selectTab(com.lover.app.feature.main.MainTab.LETTERS)
                "anniversaries" -> mainViewModel.selectTab(com.lover.app.feature.main.MainTab.ANNIVERSARY)
                "outings" -> mainViewModel.selectTab(com.lover.app.feature.main.MainTab.HOME)
            }
            mainViewModel.refreshSessionQuietly()
        }
    }

    // During reveal, Lover (pink) sits under the rose curtain.
    val soloMode = when {
        state.accessToken == null -> false
        revealVisible -> false
        !state.linked -> true
        else -> false
    }

    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, mainViewModel) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> mainViewModel.setForeground(true)
                Lifecycle.Event.ON_RESUME -> mainViewModel.refreshSessionQuietly()
                Lifecycle.Event.ON_STOP -> mainViewModel.setForeground(false)
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            mainViewModel.setForeground(false)
        }
    }

    LoverTheme(soloMode = soloMode) {
        Surface(modifier = Modifier.fillMaxSize()) {
            LaunchedEffect(state.accessToken) {
                if (state.accessToken == null) {
                    noticeStore.clearAll()
                    revealVisible = false
                    revealLinkId = null
                } else {
                    requestNotificationPermission()
                }
            }

            Box(modifier = Modifier.fillMaxSize()) {
                when {
                    !state.sessionLoaded ||
                        (state.accessToken != null && (!restoreComplete || !state.sessionReady)) -> {
                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator()
                        }
                    }
                    state.accessToken == null -> {
                        val authViewModel: AuthViewModel = hiltViewModel()
                        AuthScreen(authViewModel)
                    }
                    !state.profileCompleted -> {
                        val onboardingViewModel: OnboardingViewModel = hiltViewModel()
                        OnboardingScreen(onboardingViewModel)
                    }
                    else -> MainScreen(
                        viewModel = mainViewModel,
                        deferTogetherDatePrompt = revealVisible,
                    )
                }

                if (splashDone) {
                    LoverNoticeHost(
                        noticeStore = noticeStore,
                        modifier = Modifier.align(Alignment.TopCenter),
                    )
                }

                ThemeTransitionOverlay(
                    visible = revealVisible,
                    onComplete = {
                        val id = revealLinkId
                        if (!id.isNullOrBlank()) {
                            mainViewModel.markCoupleThemeRevealShown(id)
                        }
                        revealVisible = false
                        revealLinkId = null
                    },
                )

                if (!splashDone) {
                    SplashScreen(onComplete = onSplashComplete)
                } else {
                    AppUpdateHost()
                }
            }
        }
    }
}
