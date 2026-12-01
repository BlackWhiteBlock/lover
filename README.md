# Lover

面向情侣的双人私密空间。正式产品由三端原生 App、统一 Fastify API 和运营管理后台组成。

## 产品与技术真源

- **Android 是 App 页面、文案、交互和状态语义的基准**。
- HarmonyOS 与 iOS 应提供相同用户结果；平台限制只能做等价适配，并记录在
  [`docs/跨端差异记录.md`](docs/跨端差异记录.md)。
- 服务端领域规则和权限以 `backend/src/modules/*`、`backend/src/domain.ts` 为准。
- 功能完成度以 [`docs/跨端验收矩阵.md`](docs/跨端验收矩阵.md) 为准。
- `UI-Figma/` 是视觉参考，不是正式交付端，也不覆盖登录、绑定等完整状态机。

## 仓库结构

| 目录 | 技术与职责 |
|---|---|
| `backend/` | Node.js、Fastify、PostgreSQL、七牛、阿里云短信；统一 API |
| `android/` | Kotlin、Jetpack Compose、Material 3；产品行为基准 |
| `harmony/` | ArkTS、ArkUI；对齐 Android |
| `ios/` | SwiftUI、Observation、URLSession；对齐 Android |
| `admin/` | Vue/Vben `web-antd` 运营后台 |
| `UI-Figma/` | Figma Make 导出的视觉原型 |
| `docs/` | 需求、技术方案、验收矩阵、平台差异和部署文档 |

## 当前产品范围

- 中国大陆手机号短信登录和可轮换会话；可选阿里云本机号一键登录
- Solo 建档与五 Tab：空间、时光、纪念、信封、我/我们
- 手机号查找并发起双向确认绑定；双方确认解绑
- 相爱天数、每日寄语、近期 8 条掠影
- 多图/视频时光、私有媒体三阶段上传、未读状态
- 年度/里程碑纪念日
- 即时信、时间胶囊和信件历史筛选
- 出行邀约、地点抽取和待补回忆
- 用户、情侣、日签和出行地点运营后台

不在当前版本：推送、生物识别锁、数据导出、账号注销、空间装扮、共同愿望单。

## 本地运行

后端要求 Node.js 20+、PostgreSQL 14+：

```bash
cd backend
cp .env.example .env
npm ci
npm run db:migrate
npm run dev
```

Android 要求 JDK 21、Android SDK 36：

```bash
cd android
./gradlew testDebugUnitTest lintDebug assembleDebug
```

HarmonyOS 使用 DevEco Studio 打开 `harmony/`；iOS 使用 Xcode 16+ 打开
`ios/Lover.xcodeproj`；Admin 在 `admin/` 中使用 Node 22 和 pnpm 11。

详细配置见各端 README。生产部署见 [`docs/后端部署.md`](docs/后端部署.md)。