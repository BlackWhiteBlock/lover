# iOS 对齐日志

## 切片 0 — 工程骨架 + 主题 — 2026-11-30

- 安卓参考：`core/design/LoverTheme.kt`、`core/design/LoverBrand.kt`、`MainActivity.kt`
- iOS 主要文件：`ios/Lover.xcodeproj`、`ios/Lover/Core/Design/`、`ios/Lover/App/LoverApp.swift`
- 验收结果：源码与工程已落在仓库。本机是 Windows，未在 Xcode 编译。
- divergence：矢量 `lover_logo.xml` 用位图 `lover_logo_full` 代替。界面锁定浅色，避免系统深色把色板反转。
- 下一切片准备：网络层与同一工程一起落地。

## 切片 1 — 网络层 + Token 静默刷新 — 2026-11-30

- 安卓参考：`core/network/ApiService.kt`、`core/network/TokenAuthenticator.kt`、`core/data/TokenStore.kt`、`core/data/AppRepository.kt`
- iOS 主要文件：`ios/Lover/Core/Network/APIClient.swift`、`ios/Lover/Core/Data/KeychainStore.swift`、`ios/Lover/Core/Data/SessionStore.swift`
- 验收结果：401 会单飞 `POST /api/auth/refresh` 并重试一次；refresh 失败清 Keychain 与本地会话。未在模拟器打到过期 token。
- divergence：iOS 模拟器默认 API 是 `http://127.0.0.1:4000/`，安卓模拟器是 `10.0.2.2`。更新接口本轮没有调用；客户端按真实 HTTP 方法发请求，PATCH 不会改成 GET。
- 下一切片准备：会话恢复接在同一 `AppRepository`。

## 切片 2 — Splash 遮罩 + 会话恢复 — 2026-11-30

- 安卓参考：`feature/splash/SplashScreen.kt`、`MainActivity.kt`
- iOS 主要文件：`ios/Lover/Feature/Splash/SplashView.swift`、`ios/Lover/App/RootView.swift`
- 验收结果：Splash 盖在加载 / 登录 / 建档 / 主壳之上。有 token 且已建档进主壳，未建档进建档，无 token 进登录。冷启动磁盘里已经绑定只记「转场已播过」。
- divergence：花瓣合心动画约为 6.8 秒，iOS 用标志淡入，大约 3.6 秒。绑定转场是玫瑰色遮罩，不是安卓那套帘幕。回到前台会安静拉首页必需数据，不预热时光 / 纪念 / 信封。
- 下一切片准备：登录页。

## 切片 3 — 短信登录 — 2026-11-30

- 安卓参考：`feature/auth/AuthScreen.kt`、`feature/auth/AuthViewModel.kt`
- iOS 主要文件：`ios/Lover/Feature/Auth/AuthView.swift`
- 验收结果：11 位手机号、6 位验证码、获取冷却、失败文案在卡片里。成功后按是否建档进入下一页。
- divergence：一键登录按钮不出现（切片 4）。短信表单直接展开，没有「其他手机号 / 验证码登录」这一步。
- 下一切片准备：建档。切片 4 跳过。

## 切片 5 — Onboarding 建档 — 2026-11-30

- 安卓参考：`feature/onboarding/OnboardingScreen.kt`、`feature/onboarding/OnboardingViewModel.kt`
- iOS 主要文件：`ios/Lover/Feature/Onboarding/OnboardingView.swift`
- 验收结果：昵称最多 30 字，性别男 / 女 / 不愿透露，生日默认约 20 年前且不能晚于今天，空间名默认「我们的小宇宙」、最多 40 字。提交 `POST /api/onboarding`。
- divergence：建档页没有可选头像。上传走媒体资源，留到头像切片。建档失败会留在表单并提示；安卓若 `sessionReady` 没恢复，会停在转圈。
- 下一切片准备：五 Tab 壳。

## 切片 6 — Main Tab 壳 — 2026-11-30

- 安卓参考：`feature/main/MainScreen.kt` 底栏与各页标题，`feature/main/MainViewModel.kt` 的 `MainTab`，`feature/main/HomeSections.kt` 顶栏日期
- iOS 主要文件：`ios/Lover/Feature/Main/MainShellView.swift`
- 验收结果：五个 Tab，文案空间 / 时光 / 纪念 / 信封 / 我或我们。未绑定用 Soleil，已绑定用 Couple。各页只有标题和安卓同款空文案。
- divergence：没有发布按钮、未读红点、出行浮球。空间页没有相爱天数和日签。这些分别属于后续切片，避免半成品入口。
- 下一切片准备：切片 4 一键登录，或切片 7 空间首页。切片 15 出行仍在打磨之前。
