# HandyCode iOS

安卓版 HandyCode 的 iOS 移植版：把**淘宝（菜鸟）、拼多多、京东**的身份码与待取包裹集中到一个 iOS 应用中。应用在 WKWebView 中使用各平台的官方登录与数据更新流程，不自建账号服务、不采集账号密码、验证码与 Cookie。

## 来源与致谢

本项目基于 **[xianhe51920/handycode](https://github.com/xianhe51920/handycode)**（MIT 协议）。自 b45 起，本仓库的**页面实现层直接采用原作者 iOS 版的实现**：原仓库 `ios/` 目录下的页面控制器（`TaobaoPageView`、`PddPageView`、`JdPageView`）、URL 策略、脚本桥、站点数据清理等 Swift 代码，以及 `app/src/main/assets` 下的全部脚本资产（拼多多同源代理与布局投影、淘宝组合页、京东身份码/订单脚本、刷新控制器等），均原样 vendored 进本仓库；本仓库自有的部分是外层界面（SwiftUI 顶栏、底部标签、液态玻璃外观）与工程/CI 打包。

- 原仓库：https://github.com/xianhe51920/handycode
- 本项目与原项目均以 [MIT 协议](LICENSE) 开源（原作者与本移植版双版权）

## 界面与功能

- 底部三标签：**淘宝 → 拼多多 → 京东**（菜鸟与淘宝同属一个账号体系，合并为一页），记住上次停留的标签；登录状态持久保存
- 顶栏为平台图标 + 名称 + 液态玻璃「退出登录」胶囊按钮，页面带各平台品牌色的淡淡背景，整体为 iOS 26 液态玻璃风格
- 页面内部为原作者的实现：每个平台的官方页面被投影成**身份码卡在上、待取包裹卡在下**的双卡布局，带各自的刷新入口；加载中有骨架屏，超时或失败有重试面板
- **淘宝**：身份码 + 待取包裹组合页，支持添加包裹、添加手机号、一键亮灯；登录页有专门的适配与主题处理
- **拼多多**：注入 `pdd-same-origin.js` 把 api.pinduoduo.com 请求接回官方同源 `/proxy/api` 路由，并有分段刷新与新版前端适配；登录成功后自动跳回取件码页；卡片区底部有退出登录按钮。⚠️ 注意：拼多多网页登录与官方 App 登录会互相挤下线，在本应用登录后尽量不要再打开官方拼多多 App（与原版说明一致）
- **京东**：身份码与订单取件码双卡，身份码页被重定向到订单列表时自动归位
- 扫码时自动提亮：检测到当前页有可见的身份码条码时，自动把屏幕亮度提到 0.85，切走后恢复
- 退出登录按平台隔离清除该平台的 Cookie 与网页数据（`SiteDataClearer`），不影响其他平台；应用升级到新构建时自动清一次网页缓存并重新加载淘宝页（不清登录态）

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
