# HandyCode iOS

安卓版 HandyCode 的 iOS 移植版：把**菜鸟、淘宝、拼多多、京东**的官方身份码与待取包裹集中到一个 iOS 应用中。应用在 WKWebView 中使用各平台的官方登录与数据更新流程，不自建账号服务、不采集账号密码、验证码与 Cookie。

## 来源与致谢

本项目移植自 **[xianhe51920/handycode](https://github.com/xianhe51920/handycode)**（MIT 协议），四个平台的官方入口地址、拼多多的同源路由脚本 `pdd-same-origin.js`、应用图标均来自原仓库。原项目为原生 Android 应用；本仓库是其 iOS（SwiftUI + WKWebView）重新实现，界面与平台适配细节为移植过程中新写。

- 原仓库：https://github.com/xianhe51920/handycode
- 本项目与原项目均以 [MIT 协议](LICENSE) 开源

## 已实现

- 底部四标签：菜鸟 → 淘宝 → 拼多多 → 京东，记住上次停留的标签；每个平台一个常驻 WebView，登录状态持久保存
- 淘宝、京东各有「身份码 / 待取（订单）」分段切换
- 拼多多注入原版 `pdd-same-origin.js`：把 api.pinduoduo.com 请求接回官方同源 /proxy/api 路由，解决网页登录后跳回登录页的问题
- 每页底部工具栏：刷新；淘宝 / 拼多多 / 京东可按站退出登录（只清该平台的 Cookie 与网页数据；菜鸟与淘宝共用会话，退出在淘宝页操作，与安卓版一致）
- 官方 App 深链交给系统打开，不会在 WebView 内报错
- 应用图标使用原项目图标

## 还没移植

- 安卓版的双卡片投影布局（身份码与待取包裹同屏合并显示）——本版为官方页面整页显示
- 拼多多分区独立刷新、京东订单取件码的原生列表识别
- 扫码时自动提亮、液态玻璃底栏与滑动切换动画

## 云端编译（GitHub Actions）

仓库带 `.github/workflows/build-ipa.yml`：每次推送到 `main` 或手动触发，都会在 GitHub 的 macOS 机器上以**无签名**方式编译并打包成 `HandyCode-unsigned.ipa`，发布到 Release **ios-latest**，同时作为 Actions 产物保存。

拿到 IPA 后，用 AltStore 或 SideStore 安装：它们会在安装时用你自己的 Apple ID 重新签名。

> 注：仓库中的图标以 `Icon1024.png.b64`（base64 文本）存放，工作流会在编译前自动还原为 PNG；本地工程目录中则直接放有 PNG 文件。

## 在 Mac 上本地编译

需要：Mac + Xcode 15 或更新版本、iPhone 数据线、一个 Apple ID。

1. 用 Xcode 打开 `HandyCode.xcodeproj`。
2. 选中项目 HandyCode → target HandyCode → Signing & Capabilities：勾选 Automatically manage signing，Team 选 Personal Team（先在 Xcode → Settings → Accounts 登录 Apple ID）。如提示 Bundle Identifier 被占用，把 `com.rayadas.handycode` 改为任意未被占用的值。
3. 连接 iPhone，顶部设备选你的 iPhone，点 Run。
4. 首次运行需在 iPhone 上信任开发者证书（设置 → 通用 → VPN 与设备管理），并打开开发者模式（设置 → 隐私与安全性 → 开发者模式）。

免费 Personal Team 签名的 App 有效期 7 天，过期后在 Xcode 里重新 Run 即可续上，登录数据不丢失。

## 免责声明

本项目为独立开发的非官方客户端，平台服务由菜鸟、淘宝、拼多多和京东各自提供。应用只在本机 WebView 中加载各平台官方页面；使用前请自行确认是否符合你所在地区的法律及各平台服务条款，因使用本应用产生的账号风险、风控或数据问题由使用者自行承担。
