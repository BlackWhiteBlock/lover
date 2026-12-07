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

## 切片 7–13、15 — 主路径内容 — 2026-11-30

- 安卓参考：`HomeSections.kt`、`MainScreen.kt`、`TimelineGallery.kt`、`ComposerScreens.kt`、`MediaDetailScreen.kt`、`LetterDetailScreen.kt`、`CoupleScreen.kt`、`feature/outing/`
- iOS 主要文件：`FeedScreens.swift`、`ContentRepository.swift`、`ContentModels.swift`、`MainShellView.swift`
- 验收结果：空间、时光、纪念、信封、我们、出行邀请都接到同一套 API。本机没有 Xcode，未在模拟器点按。
- divergence：没有阿里云 iOS SDK，登录仍只有短信。时光不支持长按排序。拆信是按钮，不是安卓的信封动效。出行浮球不能拖动。视频封面生成失败时，这条视频会按后端规则保存失败并提示。

## 我们页、首页、建档头像、上传卡片、版本检查、推送合同 — 2026-12-04

- 安卓参考：`MainScreen.kt` 情侣卡片与上传卡、`HomeSections.kt` 掠影与寄语、`OnboardingScreen.kt`、`AppUpdate.kt`、`LoverPush.kt`
- iOS 主要文件：`ProfileCards.swift`、`FeedScreens.swift`、`OnboardingView.swift`、`AppUpdateHost.swift`、`SignedMedia.swift`、`LoverPush.swift`
- 验收结果：我们页改为未绑定、等待确认、收到邀请、已绑定四张人物卡，编辑收进弹层。首页掠影改为拼贴并每 7 秒轮播，未设置在一起日期的天数卡可点开日期层。建档可选头像，上传失败不回滚建档。上传卡补了进度条、说明和张数。Release 包会请求 `platform=ios` 的版本检查并打开 App Store。签名图按去掉易变 query 的键缓存。
- divergence：iOS 更新不下载安装包，只打开 `storeUrl`。极光 iOS SDK 未放入工程时，登记调用读不到 RegistrationID，不会打登记接口，也没有额外入口。一键登录在没有 `ATAuthSDK.framework` 时仍显示暂不可用并展开短信。Debug 包不做版本检查，与安卓 Debug 一致。
- 后端：`push_devices.platform` 增加 `ios`，极光下发增加 iOS 通知体。小米厂商通道仍只在安卓。

## 一键登录接入、登录与时光页对照 — 2026-12-04

- 安卓参考：`PnvsLoginHelper.kt`、`AuthViewModel.kt`、`TimelineGallery.kt` 的待完成邀约卡、`UnreadMemoryIcon.kt`、`MainScreen.kt` 纪念日封面
- iOS 主要文件：`LoverPnvsBridge.m`、`AuthView.swift`、`Models.swift`、`FeedScreens.swift`
- 验收结果：号码认证改为直接调用已链入的 `ATAuthSDK_D`。准备阶段做鉴权、一键登录环境检测和预取号。授权页是底部卡片，协议未勾选时弹出「请阅读并同意以下条款」，点「同意并登录」继续取号。取消或切换方式展开短信，取号失败也回到短信。时光页待完成邀约改成「待完成 · 邀约」卡片，未读入口改成心形角标，纪念日封面走签名图缓存。
- divergence：授权页是阿里云 iOS 控件，按钮和协议文案对齐，花瓣和安卓自定义动画不在这一层。未读角标没有安卓那套光点和弹跳。极光 iOS SDK 仍未放入，推送登记保持空操作。绑定转场仍是玫瑰色遮罩。纪念日封面的创建、替换、删除三端都还没做。

## 补齐启动、排序、拆信、浮球、一键登录入口 — 2026-11-30

- 安卓参考：`SplashScreen.kt`、`heart_petal.xml`、`MediaComposeGrid.kt`、`LetterDetailScreen.kt`、`OutingEntryBall`、`AuthScreen.kt`
- iOS 主要文件：`SplashView.swift`、`MediaDraftGrid.swift`、`LetterDetailSheet`、`OutingEntryBall.swift`、`AuthView.swift`、`LoverPnvsBridge.m`
- 验收结果：启动按 6.8 秒花瓣合心。时光编辑可长按拖动排序并按这个顺序提交。封存信打开后先播信封掀开，再显示正文。已绑定用户的空间页有可拖动浮球，松手吸边。登录页先显示一键登录，短信收在「其他手机号 / 验证码登录」后面。
- divergence：仓库里没有阿里云 iOS SDK 二进制。未把 `ATAuthSDK.framework` 加进 Xcode 时，按钮是「本机号码一键登录（暂不可用）」，短信表单会展开。后端已接受 `platform=ios` 和 `PNVS_IOS_SDK_SECRET`。绑定转场仍是玫瑰色遮罩。视频封面生成失败时，这条视频会按后端规则保存失败并提示。本机没有 Xcode，未编译。

## 邀约记录卡收藏心形 + 对齐 fixture 测试 — 2026-12-07

- 安卓参考：`OutingScreen.kt` 的 `OutingHistoryCard` 心形与取消喜欢弹层、`OutingViewModel.kt` keepFavorite/dropFavorite、`ApiService.kt` favorite/unfavorite、`MainScreen.kt` 信封角标兜底、`AssetUploader.kt` 上传文案、`AppRepository.addMediaBatch` 不重复创建
- iOS 主要文件：`APIClient.swift`（unfavoriteOutingPlace，DELETE）、`ContentRepository.swift`、`OutingPlayView.swift`（OutingHistoryView/OutingHistoryCardView）、`AppRepository.swift`（可注入 api 的 init，行为不变）、`LoverTests/AlignmentFixtureTests.swift`
- 验收结果：已完成邀约卡（accepted + completedAt + placeId 非空）显示 32pt 心形；未收藏点按 POST 收进并提示「已收进我们喜欢的地址」，已收藏先弹「取消喜欢这个地址？」确认（确认「取消喜欢」/取消「先留着」）再 DELETE 并提示「已移出我们喜欢的地址」。命令行 `xcodebuild build` 与 `build-for-testing`（Xcode 27.2，generic/platform=iOS Simulator，免签名）均通过。fixture 测试覆盖：信封角标本地未拆兜底、上传 413/size/mime 按图片视频区分文案、第二文件上传失败时 createMedia 从未发出且上传卡移除、favorite POST / unfavorite DELETE 合同。
- 更正：此前多条切片记录的「本机没有 Xcode，未编译」已过时——工程已在用户本机 Xcode 编译并调试；本轮命令行回归编译亦通过。模拟器 runtime 尚未安装，测试执行与点按验收待后续。
- divergence：无新增。心形用 SF Symbols `heart.fill`/`heart` 等价安卓 Material Favorite/FavoriteBorder；确认弹层用 SwiftUI alert，按钮着色随系统（文案与行为一致）。
- 后续升级切片（本轮不做，按优先级）：
  1. 极光 iOS SDK 集成（需 SDK 包与 AppKey；当前推送登记为空操作）
  2. `FeedScreens.swift`（约 2800 行）按页面拆分重构
  3. PR #3/#4/#5/#6/#7 的 iOS 模拟器/真机验收
  4. 一键登录真机验收（需后端 `PNVS_IOS_SDK_SECRET`）
  5. 纪念日封面创建/替换/移除（按规则先补安卓，再移植 iOS）
  6. 安装模拟器 runtime 后运行 `AlignmentFixtureTests` 与 smoke

## 修复退出登录/注销等确认弹层无动作 — 2026-12-07

- 安卓参考：`MainScreen.kt` 账号页与「我们」页的 confirm 弹层（点击确认后执行 logout/delete/unbinding）
- iOS 主要文件：`FeedScreens.swift`（ProfilePage.confirmAction、AccountSettingsPage.applyConfirm 及两处 alert 按钮）
- 问题：用户报告「我们 → 账号 → 退出登录 → 确认」后没有退出。根因是 SwiftUI alert 按钮里 `Task { await applyConfirm() }` 异步读 `confirm`，而 alert 收起时绑定 setter 已先把 `confirm` 置 nil，Task 执行时读到 nil 走 default 分支，操作被静默吞掉。同模式影响注销账号、答应分开、收回申请。
- 修复：在按钮闭包里同步捕获 `let action = confirm` 再传入 `confirmAction(_:)` / `applyConfirm(_:)`；弹层文案与行为不变。`OutingPlayView` 取消喜欢弹层用 `presenting:` 传值，不受此问题影响。
- 验收结果：命令行 `xcodebuild build`（generic/platform=iOS Simulator，免签名）通过；退出后 `SessionStore.clearSession` 清空 token，`RootView` 切回登录页的逻辑已核对。真机点按验收待用户在 Xcode 运行确认。
- divergence：无新增（纯 iOS 实现缺陷修复，行为向安卓对齐）。

## 修复首页「玩」悬浮球拖动变形 — 2026-12-07

- 安卓参考：`OutingScreen.kt` `OutingEntryBall`（offset 管位置、graphicsLayer 管缩放/旋转，两者分离）
- iOS 主要文件：`OutingEntryBall.swift`（BallCanvas.pan / place）
- 问题：用户报告拖动悬浮球时形状变成各种形状。根因是 transform（1.12 缩放 + ±8° 旋转）非 identity 时读写 `ball.frame`：读到的是随旋转角变化的外接矩形，写回又拉伸 bounds，每帧互相污染导致球体变形。
- 修复：拖动与吸边定位全部改用 `ball.center`（不受 transform 影响），bounds 恒定 56×56；吸边判定与 yFraction 改从 center 推导逻辑原点，与安卓 dragX/dragY 语义一致。缩放、倾斜、吸边弹簧、发光呼吸等视觉行为不变。
- 验收结果：命令行 `xcodebuild build`（generic/platform=iOS Simulator，免签名）通过；真机拖动验收待用户在 Xcode 运行确认。
- divergence：无新增。

## 去哪玩「今天去哪儿」背景图对齐安卓 — 2026-12-07

- 安卓参考：`OutingScreen.kt` `PlaceCard`（无远程图时 `painterResource(R.drawable.outing_idle)` + ContentScale.Crop，上覆黑 0.12 → 0x4A2A32 0.46 垂直渐变）
- iOS 主要文件：`OutingPlayView.swift`（placeCard）、新增 `Assets.xcassets/OutingIdle.imageset/outing_idle.jpg`（从安卓 `drawable-nodpi/outing_idle.jpg` 字节级复制，1280×720）
- 验收结果：随机地址前的「今天去哪儿」_idle 卡片（以及抽到无图地址时）背景改为与安卓同一张图，填充裁切等价 Crop，渐变遮罩与白字保持不变。命令行 `xcodebuild build` 通过，`assetutil --info` 确认 OutingIdle 已编入 Assets.car。真机视觉验收待用户在 Xcode 运行确认。
- divergence：无新增。

## 日期选择统一下拉底部弹层（对齐安卓 LoverDateField）— 2026-12-07

- 安卓参考：`SoftInputs.kt` `LoverDateField`/`LoverDatePickerSheet`（只读字段 + 日历图标，ModalBottomSheet 滚轮 + 确认）；各调用点范围约束（OnboardingScreen、MainScreen、ComposerScreens、OutingScreen）
- iOS 主要文件：新增 `Core/Design/LoverDateField.swift`（LoverDateField + LoverDateSheet）；替换 7 处 compact DatePicker：`OnboardingView.swift` 生日、`MainShellView.swift` 在一起日子提示、`ProfileCards.swift` 空间编辑、`FeedScreens.swift` 时光草稿日期/补遗憾记录日期/纪念日期/拆信日期
- 验收结果：字段显示格式 yyyy年M月d日、弹层预览带星期（对齐 dateWithWeekday），主题背景 + 拖拽把手 + 半屏 detent + 滚轮 + 确认；点确认才写回，下拉关闭不改值。范围对齐安卓：生日/在一起日子/时光草稿/补遗憾 maxDate=今天，拆信日期 minDate=明天（此前 iOS 无此约束，本轮补齐），纪念日无范围；默认 1970–2100。去哪玩页邀约日期/时间本就是底部弹层，保持不变。命令行 `xcodebuild build` 通过；真机点按验收待用户在 Xcode 运行确认。
- divergence：滚轮用 SwiftUI `.wheel` DatePicker（zh_CN 自带年月日后缀），等价安卓自绘 WheelNumberPicker；弹层用系统 sheet 圆角而非安卓 28dp 自绘顶角，平台控件差异，行为一致。

## 时光/纪念/信封创作改整页（对齐安卓 ComposerHost）— 2026-12-07

- 安卓参考：`ComposerScreens.kt` `ComposerHost`（fillMaxSize 整页 + BackHandler + ComposerScaffold）、`MainScreen.kt` 纪念日编辑整页覆盖
- iOS 主要文件：`MainShellView.swift`（创建时光/信封）、`FeedScreens.swift`（纪念日创建编辑、补遗憾、MediaComposeSheet/LetterComposeSheet 背景、AnniversaryEditor 背景）、`TimelineMediaViews.swift`（时光编辑）、`OutingPlayView.swift`（出行补遗憾）
- 验收结果：6 处创作入口 `.sheet` → `.fullScreenCover`，与安卓独立整页对齐；不再支持下滑手势关闭，避免长草稿误丢，关闭走显式「关闭/返回」按钮（原有）。MediaComposeSheet/LetterComposeSheet 补主题背景 ignoresSafeArea（原依赖 sheet 默认底色），AnniversaryEditor 背景改 ignoresSafeArea；LetterComposeSheet 补 mood 环境变量。编辑逻辑、文案、保存/删除行为零改动。快速选择类（日期/城市/筛选）仍用底部弹层，形成「选择=弹层、创作/浏览=整页」分层。命令行 `xcodebuild build` 通过；真机点按验收待用户在 Xcode 运行确认。
- divergence：无新增（iOS 内部类型名仍叫 *Sheet，仅命名遗留，呈现形态已是整页）。

## 创作页逐页对齐安卓 ComposerScaffold（标题/返回箭头/内部视觉）— 2026-12-07

- 安卓参考：`ComposerScreens.kt` `ComposerScaffold`/`SoftEditorChip`/`MediaComposeScreen`/`MediaEditScreen`/`AnniversaryComposeScreen`/`AnniversaryEditScreen`/`LetterComposeScreen`；`OutingScreen.kt` 补遗憾页与 `FavoriteOffer`；`MediaComposeGrid.kt` `ReorderableMediaDraftGrid`；`SoftInputs.kt` `SoftTextField`/`LoverDateField supportingText`
- iOS 主要文件：新增 `Core/Design/LoverComposerPage.swift`（LoverComposerPage 脚手架 + LoverEditorChip + LoverDangerOutlineButton）；`SoftField.swift` 增 minLines 多行；`LoverDateField.swift` 增 supportingText；`MediaDraftGrid.swift` 重构（网格本体 + MediaPickEmptyCard + MediaAddButton）；`FeedScreens.swift` 四个创作页重写
- 标题/副标题逐字对齐：创建时光 mood.solo?「存下这一刻的时光」:「存下这些属于我们的时光」，副标题「添加照片或视频」/「已选 N 项 · 点击预览 · 长按排序」；编辑时光「可修改描述与媒体 · 长按拖动排序」/「仅可修改文字描述」；补遗憾「补记这次时光」；纪念日「新建纪念日」/「编辑纪念日」+ solo 副标题/「修改这个重要的日子」；信封「写给 TA」+「即刻送达的一封情书」/「封存到未来的时间胶囊」。
- 导航栏：弃用 NavigationStack 系统栏与文字「关闭/返回」，改自绘渐变顶栏（blush 0.85→background）+ chevron.left 返回图标（accent，48pt 点击区）+ 标题 22pt serif / 副标题 10pt stone；纪念日/信封右上保留「保存/寄出/封存」文字按钮（showTopAction），时光/补遗憾仅底部主按钮（52h 圆角 22，soft/禁用 softOutline），内容区背景渐变 background→softSurface 0.55，间距 18/水平 20/底 24。
- 内部视觉：媒体网格 tile 改 blush 底 + 居中 play.circle 28 视频角标 + 左下序号标签（soft 0.9 圆角 6）+ 右上 28pt 移除钮；空态改 180h 圆角 28 卡片（56 blush 圆 + photo.badge.plus + 「添加照片或视频」/「最多 20 项，支持混选」）；「继续添加（还可 N 项）」独立 TextButton；提示「长按拖动可调整顺序」按安卓条件显示（创建常有、编辑/补遗憾仅 >1 项）；输入框改「这一刻想说…」/「写给这段时光的一句话」minLines 3、信封「想对 TA 说的话」/「写下此刻的心意…」minLines 10；日期字段补 supportingText（拍摄日期/仅创建者/草稿日期/到期前无法阅读）；信封 Toggle 改勾选方块（soft 勾选色）+「在绑定另一半以后，自动开启」，「拆信日期」改「解锁日期」；删除按钮统一圆角 22 描边 + trash 图标 + 0xC45C5C（编辑时光用 mood.error + 主题 outline 描边，无图标）；补遗憾删除按钮无条件显示（对齐安卓）；编辑时光保存改 dirty 判定（文案/日期/媒体顺序变更才可点）；收藏推荐页去导航栏，整页居中对齐 FavoriteOffer（圆角 28 主按钮 + 「先不收藏」）。
- 行为修正：信封保存参数对齐安卓 takeIf 语义——仅时间胶囊且未勾选自动开启时传 unlockDate，unlockOnBind 仅胶囊态生效（此前即时信也会误传）。
- 验收结果：命令行 `xcodebuild build`（generic/platform=iOS Simulator，免签名）通过；真机逐页视觉验收待用户在 Xcode 运行确认。
- divergence：图标用 SF Symbols 映射（ArrowBack→chevron.left、AddPhotoAlternate→photo.badge.plus、PlayCircle→play.circle、Cancel→xmark.circle.fill、Delete→trash、Favorite→heart.fill、Place→mappin.and.ellipse）；Material Checkbox 用自绘勾选方块等价；SoftTextField 浮动标签沿用 iOS 既有「标签在上方」样式（视觉层级一致，非逐像素复刻 Material 浮动动画）；创建时光「优先使用第一张照片拍摄日期」预填暂缺（PickedMedia 无 takenDate 字段，supportingText 文案已对齐），待后续补齐；拖拽排序用 SwiftUI draggable/dropDestination 等价安卓 reorderable 库，无拖动缩放/透明度动画。


