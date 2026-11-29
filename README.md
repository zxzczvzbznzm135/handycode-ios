# HandyCode iOS

安卓版 HandyCode 的 iOS 移植版：把**淘宝（菜鸟）、拼多多、京东**的身份码与待取包裹集中到一个 iOS 应用中。应用在 WKWebView 中使用各平台的官方登录与数据更新流程，不自建账号服务、不采集账号密码、验证码与 Cookie。

## 来源与致谢

本项目移植自 **[xianhe51920/handycode](https://github.com/xianhe51920/handycode)**（MIT 协议），各平台的官方入口地址、拼多多的同源路由脚本 `pdd-same-origin.js`、京东订单脚本 `jd-orders.js`、应用图标均来自原仓库。原项目为原生 Android 应用；本仓库是其 iOS（SwiftUI + WKWebView）重新实现，界面与平台适配细节为移植过程中新写。

- 原仓库：https://github.com/xianhe51920/handycode
- 本项目与原项目均以 [MIT 协议](LICENSE) 开源

## 界面与功能

- 底部三标签：**淘宝 → 拼多多 → 京东**（菜鸟与淘宝同属一个账号体系，已合并为一页），记住上次停留的标签；每个平台一个常驻 WebView，登录状态持久保存
- 每个平台一页双卡布局（同原版发布文章的排版）：**身份码在上、待取包裹在下**，每张卡有独立的刷新按钮；顶栏为平台图标 + 名称 + 液态玻璃「退出登录」胶囊按钮；页面带各平台品牌色的淡淡背景，整体为 iOS 26 液态玻璃风格
- **身份码原生重绘**：淘宝、拼多多、京东的身份码都会被识别出来，在原生白色面板中重新呈现——脱敏手机号、正立的条码、等宽字体的码值——不再受官方页面里条码方向、样式的影响；面板右上角可切回原页
- **待取包裹原生列表**：只显示取件码（大号等宽字体）、站点与包裹信息，不掺官方页面的广告与推荐；没有待取件时显示原生空状态
  - 拼多多 / 淘宝：监听官方接口返回的数据并提取取件码
  - 京东：复用原版 `jd-orders.js`，从订单数据中提取取件码
- 退出登录按平台清除该平台的 Cookie 与网页数据

## 平台适配说明

- **拼多多**：注入原版 `pdd-same-origin.js`，把 api.pinduoduo.com 的请求接回官方同源 `/proxy/api` 路由；登录成功后自动跳回取件码页。⚠️ 注意：拼多多网页登录与官方 App 登录会互相挤下线，在本应用登录后尽量不要再打开官方拼多多 App（与原版说明一致）。
- **淘宝 / 菜鸟**：待取包裹数据来自菜鸟的包裹接口；若账号触发风控、要求验证手机号，需先在卡片里完成验证，接口才会返回数据；接口返回为空时即显示「暂无待取包裹」。
- **京东**：身份码页若被重定向到订单列表，会自动回到身份码页。

## 云端编译（GitHub Actions）

仓库带 `.github/workflows/build-ipa.yml`：每次推送到 `main` 或手动触发，都会在 GitHub 的 macOS 机器上以**无签名**方式编译并打包成 `HandyCode-unsigned.ipa`，发布到 Release **ios-latest**，同时作为 Actions 产物保存。

拿到 IPA 后，用 AltStore 或 SideStore 安装：它们会在安装时用你自己的 Apple ID 重新签名。

> **升级时请直接覆盖安装，不要先删除旧版**，否则各平台的登录数据会丢失。
> 注：仓库中的图标以 `Icon1024.png.b64`（base64 文本）存放，工作流会在编译前自动还原为 PNG；本地工程目录中则直接放有 PNG 文件。

## 在 Mac 上本地编译

需要：Mac + 最新版 Xcode、iPhone 数据线、一个 Apple ID。本项目最低系统版本为 **iOS 26**。

1. 用 Xcode 打开 `HandyCode.xcodeproj`。
2. 选中项目 HandyCode → target HandyCode → Signing & Capabilities：勾选 Automatically manage signing，Team 选 Personal Team（先在 Xcode → Settings → Accounts 登录 Apple ID）。如提示 Bundle Identifier 被占用，把 `com.rayadas.handycode` 改为任意未被占用的值。
3. 连接 iPhone，顶部设备选你的 iPhone，点 Run。
4. 首次运行需在 iPhone 上信任开发者证书（设置 → 通用 → VPN 与设备管理），并打开开发者模式（设置 → 隐私与安全性 → 开发者模式）。

免费 Personal Team 签名的 App 有效期 7 天，过期后在 Xcode 里重新 Run 即可续上，登录数据不丢失。

## 免责声明

本项目为独立开发的非官方客户端，平台服务由菜鸟、淘宝、拼多多和京东各自提供。应用只在本机 WebView 中加载各平台官方页面；使用前请自行确认是否符合你所在地区的法律及各平台服务条款，因使用本应用产生的账号风险、风控或数据问题由使用者自行承担。
