import SwiftUI

struct PlatformPage {
    let title: String
    let url: URL
    /// Relative height share when several cards share one platform page.
    var weight: Double = 1
    /// Inject the original app's jd-identity.js presentation script (JD identity page only):
    /// the official page renders its code sideways; the script re-presents it upright.
    var injectJdIdentity: Bool = false
}

struct Platform: Identifiable {
    let id: String
    let name: String
    let systemImage: String
    /// Brand accent used for the header icon and the page's soft background tint.
    let accent: Color
    /// Sections shown as stacked cards on one page, identity code first — the layout
    /// from the original HandyCode release article: 身份码在上，待取包裹在下.
    let pages: [PlatformPage]
    /// Domains whose cookies / website data are removed on logout. Empty = no logout button.
    let logoutDomains: [String]
    let injectPddSameOrigin: Bool

    static let all: [Platform] = [
        // Cainiao and Taobao share one account system, so they live in a single tab:
        // Taobao identity code, Cainiao identity code, then pending packages.
        Platform(
            id: "taobao",
            name: "淘宝",
            systemImage: "bag",
            accent: Color(red: 1.0, green: 0.42, blue: 0.0),
            pages: [
                PlatformPage(title: "身份码", url: URL(string: "https://pages-fast.m.taobao.com/wow/z/uniapp/1011717/last-mile-fe/end-collect-platform/identity-code")!),
                PlatformPage(title: "菜鸟身份码", url: URL(string: "https://page.cainiao.com/cn-app-web/identity-code/index.html#/")!),
                PlatformPage(title: "待取包裹", url: URL(string: "https://pages-fast.m.taobao.com/wow/z/uniapp/1100333/last-mile-fe/m-end-school-tab/home")!, weight: 1.5)
            ],
            logoutDomains: ["taobao.com", "tmall.com", "cainiao.com", "alipay.com"],
            injectPddSameOrigin: false
        ),
        Platform(
            id: "pdd",
            name: "拼多多",
            systemImage: "cart",
            accent: Color(red: 0.89, green: 0.16, blue: 0.20),
            pages: [
                PlatformPage(title: "取件码", url: URL(string: "https://m.pinduoduo.net/mdkd/package?tab=ID_CODE")!)
            ],
            logoutDomains: ["pinduoduo.net", "pinduoduo.com"],
            injectPddSameOrigin: true
        ),
        Platform(
            id: "jd",
            name: "京东",
            systemImage: "box.truck",
            accent: Color(red: 0.85, green: 0.10, blue: 0.15),
            pages: [
                PlatformPage(title: "身份码", url: URL(string: "https://convenient-h5.jd.com/identityCode?channel=xueshengjirukou")!, injectJdIdentity: true),
                PlatformPage(title: "订单取件码", url: URL(string: "https://trade.m.jd.com/order/orderlist_jdm.shtml")!, weight: 1.5)
            ],
            logoutDomains: ["jd.com"],
            injectPddSameOrigin: false
        )
    ]
}
