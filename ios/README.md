# Lover iOS

SwiftUI 工程，界面与交互对齐安卓 `android/app/src/main/java/com/lover/app/`。

## 打开

在 Mac 上用 Xcode 16 或更新版本打开 `ios/Lover.xcodeproj`，选中 scheme **Lover**，目标选 iPhone 模拟器，然后 Run。

首次签名：Target → Signing & Capabilities 里选中你的 Team。只跑模拟器时，个人团队即可。

最低系统 iOS 17。Bundle ID `com.loverlyy.app`。

## 后端地址

模拟器访问本机后端，默认 `http://127.0.0.1:4000/`（安卓模拟器是 `10.0.2.2`）。

改 `ios/Lover/Info.plist` 的 `LoverAPIBaseURL`。本地 HTTP 已允许 `NSAllowsLocalNetworking`。

先在仓库 `backend/` 把服务跑在 4000 端口，再打开 App。

## 本轮范围

短信登录、建档、五 Tab 的真实内容都已接上：空间（相爱天数、日签、掠影）、时光（列表、年份、未读、发布、详情、长按排序）、纪念、信封（拆信动效）、我们（绑定、解绑、头像、合照、退出），以及可拖动的出行浮球。启动动画是约 6.8 秒的花瓣合心。

登录页以「本机号码一键登录」为主按钮。阿里云号码认证动态库在 `ios/Vendor/AliyunNumberAuth/ATAuthSDK_D.xcframework`，工程已链接并 Embed。后端配好 `PNVS_IOS_SDK_SECRET` 后，真机才能拉起授权页。模拟器没有蜂窝网络，按钮会走短信。

对齐记录见 `docs/ios-alignment-log.md`。
