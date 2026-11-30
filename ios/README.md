# Lover iOS

SwiftUI 工程，界面与交互对齐安卓 `android/app/src/main/java/com/lover/app/`。本轮做到短信登录、建档和五 Tab 壳。

## 打开

在 Mac 上用 Xcode 16 或更新版本打开 `ios/Lover.xcodeproj`，选中 scheme **Lover**，目标选 iPhone 模拟器，然后 Run。

首次签名：Target → Signing & Capabilities 里选中你的 Team。只跑模拟器时，个人团队即可。

最低系统 iOS 17。Bundle ID `com.lover.app`。

## 后端地址

模拟器访问本机后端，默认 `http://127.0.0.1:4000/`（安卓模拟器是 `10.0.2.2`）。

改 `ios/Lover/Info.plist` 的 `LoverAPIBaseURL`。本地 HTTP 已允许 `NSAllowsLocalNetworking`。

先在仓库 `backend/` 把服务跑在 4000 端口，再打开 App。

## 本轮范围

- Splash 遮罩、会话恢复、短信登录、建档、五个空 Tab
- 401 时单飞刷新 token，失败回登录
- 未做：本机号一键登录、空间内容、时光、纪念、信封、绑定、头像、出行

对齐记录见 `docs/ios-alignment-log.md`。
