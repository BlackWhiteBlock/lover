# 阿里云号码认证 Android SDK

请从 [号码认证控制台 → API & SDK](https://dypns.console.aliyun.com/) 下载 **Android** SDK，将解压后的 **3 个 aar** 全部放入本目录：

- `auth_*.aar`（主包）
- `logger_*.aar`
- `main_*.aar`

放入后 Sync Gradle，一键登录即可使用真实 SDK。未放入时 App 仍可编译，登录页仅展示短信登录。

同目录里的推送包不要删：

- `MiPush_SDK_Client_*.jar`：小米
- `oppo_push.aar`：OPPO / 一加 / realme
- `vivo_push_*.jar`：vivo / iQOO

华为和荣耀走 Maven，不在这个目录。AppId 配在构建环境变量里，见服务端 `.env.example` 旁边的说明。
