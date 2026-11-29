import Foundation

struct PlatformPage {
    let title: String
    let url: URL
}

struct Platform: Identifiable {
    let id: String
    let name: String
    let systemImage: String
    let pages: [PlatformPage]
    /// Domains whose cookies / website data are removed on logout. Empty = no logout button.
    let logoutDomains: [String]
    let injectPddSameOrigin: Bool

    static let all: [Platform] = [
        Platform(
            id: "cainiao",
            name: "菜鸟",
            systemImage: "shippingbox",
            pages: [
                PlatformPage(title: "身份码", url: URL(string: "https://page.cainiao.com/cn-app-web/identity-code/index.html#/")!)
            ],
            // Cainiao shares the Taobao session; logout is handled on the Taobao tab, as in the Android app.
            logoutDomains: [],
            injectPddSameOrigin: false
        ),
        Platform(
            id: "taobao",
            name: "淘宝",
            systemImage: "bag",
            pages: [
                PlatformPage(title: "身份码", url: URL(string: "https://pages-fast.m.taobao.com/wow/z/uniapp/1011717/last-mile-fe/end-collect-platform/identity-code")!),
                PlatformPage(title: "待取包裹", url: URL(string: "https://pages-fast.m.taobao.com/wow/z/uniapp/1100333/last-mile-fe/m-end-school-tab/home")!)
            ],
            logoutDomains: ["taobao.com", "tmall.com", "cainiao.com", "alipay.com"],
            injectPddSameOrigin: false
        ),
        Platform(
            id: "pdd",
            name: "拼多多",
            systemImage: "cart",
            pages: [
                PlatformPage(title: "取件", url: URL(string: "https://m.pinduoduo.net/mdkd/package?tab=ID_CODE")!)
            ],
            logoutDomains: ["pinduoduo.net", "pinduoduo.com"],
            injectPddSameOrigin: true
        ),
        Platform(
            id: "jd",
            name: "京东",
            systemImage: "box.truck",
            pages: [
                PlatformPage(title: "身份码", url: URL(string: "https://convenient-h5.jd.com/identityCode?channel=xueshengjirukou")!),
                PlatformPage(title: "订单取件码", url: URL(string: "https://trade.m.jd.com/order/orderlist_jdm.shtml")!)
            ],
            logoutDomains: ["jd.com"],
            injectPddSameOrigin: false
        )
    ]
}
