import SwiftUI
import WebKit

/// A barcode recognised on an official page and re-drawn natively by the app,
/// so the card UI stays consistent and the code is always upright.
struct ExtractedCode {
    var image: UIImage?
    var code: String = ""
    var phone: String = ""
    var note: String = ""
    var sig: String = ""
}

/// One pending parcel reduced to what matters: its pickup code.
struct ParcelItem: Identifiable {
    var id: String
    var code: String
    var title: String = ""
    var detail: String = ""
}

/// Native pending-parcels state for a card: "items" or "empty".
/// (Login / loading / error states keep the official page visible instead.)
struct ParcelsState {
    var status: String
    var items: [ParcelItem] = []
}

/// Owns one persistent WKWebView per (platform, page) so logins and page state
/// survive tab switches. Web data lives in the default (persistent) store,
/// so platform logins also survive app restarts.
final class WebViewStore: NSObject, ObservableObject {
    static let shared = WebViewStore()

    private var webViews: [String: WKWebView] = [:]
    private var codeTimers: [ObjectIdentifier: Timer] = [:]
    private var messageProxies: [String: ParcelsMessageProxy] = [:]
    private var lastIdentityRedirect: Date = .distantPast
    private var pddSawLogin: Set<String> = []
    private var pddReturned: Set<String> = []

    /// Latest natively re-drawn code per card key ("platform#pageIndex").
    @Published var codes: [String: ExtractedCode] = [:]

    /// Latest native pending-parcels state per card key.
    @Published var parcels: [String: ParcelsState] = [:]
    @Published var parcelsDebug: [String: String] = [:]
    @Published var navDebug: [String: String] = [:]
    private var navChains: [String: [String]] = [:]

    private func recordNav(_ webView: WKWebView) {
        guard let key = webViews.first(where: { $0.value === webView })?.key,
              key.hasPrefix("pinduoduo#"),
              let url = webView.url else { return }
        let step = url.path + (url.query.map { "?" + $0 } ?? "")
        var chain = navChains[key] ?? []
        if chain.last != step {
            chain.append(step)
            if chain.count > 6 { chain.removeFirst(chain.count - 6) }
            navChains[key] = chain
            navDebug[key] = chain.joined(separator: " > ")
        }
    }

    private static func loadScript(_ name: String) -> String? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return source
    }

    private func key(platform: Platform, pageIndex: Int) -> String {
        "\(platform.id)#\(pageIndex)"
    }

    func webView(for platform: Platform, pageIndex: Int) -> WKWebView {
        let key = key(platform: platform, pageIndex: pageIndex)
        if let existing = webViews[key] { return existing }

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        // Taobao's SMS login continues in a popup window; allow JS to open windows
        // (they are loaded in the same web view via the UI delegate below).
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        // Pinduoduo's H5 talks to its API through the official same-origin
        // /proxy endpoint; the original app's script sets that up and adds
        // station-location fallbacks. (Removing it broke PDD's data flow.)
        if platform.id == "pinduoduo", let script = Self.loadScript("pdd-same-origin") {
            config.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true)
            )
        }

        // The login page's app-launch button is rewired by the original app's
        // script to fire the package deep link, which the policy delegate
        // below converts back into the web page once logged in.
        if platform.id == "pinduoduo", let script = Self.loadScript("pdd-login-client") {
            config.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            )
        }

        // Barcode extractor: recognises the official barcode on identity pages
        // and publishes it for native re-drawing (see ExtractedCode).
        let extractor = platform.pages[pageIndex].extractor
        if !extractor.isEmpty, let script = Self.loadScript("hc-extract-\(extractor)") {
            config.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
            )
        }

        // Pending-parcels extractor: JD reuses the original app's jd-orders.js
        // (hooks the orders API at document start); Taobao/PDD use a DOM scraper.
        let parcelsKind = platform.pages[pageIndex].parcels
        if parcelsKind == "jd", let script = Self.loadScript("jd-orders") {
            config.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: false)
            )
        } else if parcelsKind == "generic", let script = Self.loadScript("hc-extract-parcels") {
            let proxy = ParcelsMessageProxy(store: self, key: key)
            messageProxies[key] = proxy
            config.userContentController.add(proxy, name: "hcParcels")
            config.userContentController.addUserScript(
                WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: false)
            )
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        // iPhone Safari UA keeps the platforms on their mobile layouts.
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webViews[key] = webView
        webView.load(URLRequest(url: platform.pages[pageIndex].url))
        if !extractor.isEmpty {
            startCodePolling(webView, key: key)
        }
        if !parcelsKind.isEmpty {
            startParcelsPolling(webView, key: key, kind: parcelsKind)
        }
        return webView
    }

    func reload(platform: Platform, pageIndex: Int) {
        let key = key(platform: platform, pageIndex: pageIndex)
        pddSawLogin.remove(key)
        pddReturned.remove(key)
        guard let webView = webViews[key] else { return }
        if webView.url == nil {
            webView.load(URLRequest(url: platform.pages[pageIndex].url))
        } else {
            webView.reload()
        }
    }

    /// Logs the platform out by deleting its cookies and site data,
    /// then reloads every page so the login screen comes back.
    func logout(platform: Platform) {
        let store = WKWebsiteDataStore.default()
        let types: Set<String> = [WKWebsiteDataTypeCookies, WKWebsiteDataTypeLocalStorage,
                                  WKWebsiteDataTypeSessionStorage, WKWebsiteDataTypeIndexedDBDatabases]
        store.fetchDataRecords(ofTypes: types) { records in
            let doomed = records.filter { record in
                platform.logoutDomains.contains { record.displayName.contains($0) }
            }
            store.removeData(ofTypes: types, for: doomed) {
                DispatchQueue.main.async {
                    for (index, page) in platform.pages.enumerated() {
                        let key = self.key(platform: platform, pageIndex: index)
                        self.codes[key] = nil
                        self.parcels[key] = nil
                        self.webViews[key]?.load(URLRequest(url: page.url))
                    }
                }
            }
        }
    }

    // MARK: - Native code extraction

    private func startCodePolling(_ webView: WKWebView, key: String) {
        let id = ObjectIdentifier(webView)
        codeTimers[id]?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self, weak webView] _ in
            guard let self, let webView else { return }
            webView.evaluateJavaScript("window.__hcCode ? JSON.stringify(window.__hcCode) : null") { result, _ in
                guard let json = result as? String,
                      let data = json.data(using: .utf8),
                      let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                    if self.codes[key] != nil { self.codes[key] = nil }
                    return
                }
                let sig = obj["sig"] as? String ?? ""
                if self.codes[key]?.sig == sig { return }
                var extracted = ExtractedCode(
                    code: obj["code"] as? String ?? "",
                    phone: obj["phone"] as? String ?? "",
                    note: obj["note"] as? String ?? "",
                    sig: sig
                )
                if let png = obj["png"] as? String, let data = Data(base64Encoded: png),
                   let image = UIImage(data: data) {
                    extracted.image = Self.upright(image)
                    self.codes[key] = extracted
                } else if let urlString = obj["imgURL"] as? String, let url = URL(string: urlString) {
                    self.codes[key] = extracted
                    URLSession.shared.dataTask(with: url) { data, _, _ in
                        guard let data, let image = UIImage(data: data) else { return }
                        DispatchQueue.main.async {
                            guard self.codes[key]?.sig == sig else { return }
                            self.codes[key]?.image = Self.upright(image)
                        }
                    }.resume()
                } else {
                    self.codes[key] = extracted
                }
            }
        }
        codeTimers[id] = timer
    }

    private func startParcelsPolling(_ webView: WKWebView, key: String, kind: String) {
        let id = ObjectIdentifier(webView)
        let expression = kind == "jd"
            ? "window.HandyJdOrders?JSON.stringify(window.HandyJdOrders.snapshot()):null"
            : "window.__hcParcels?JSON.stringify(window.__hcParcels):null"
        let timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self, weak webView] _ in
            guard let self, let webView else { return }
            webView.evaluateJavaScript(expression) { result, _ in
                guard let json = result as? String,
                      let data = json.data(using: .utf8),
                      let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                    if self.parcels[key] != nil { self.parcels[key] = nil }
                    return
                }
                if kind == "jd" {
                    self.applyJdParcels(obj, key: key)
                } else {
                    self.applyGenericParcels(obj, key: key)
                }
            }
        }
        codeTimers[id] = timer
    }

    private func applyJdParcels(_ obj: [String: Any], key: String) {
        let login = obj["login"] as? Bool ?? false
        let problem = obj["problem"] as? String ?? ""
        let ready = obj["ready"] as? Bool ?? false
        guard !login, problem.isEmpty, ready else {
            if parcels[key] != nil { parcels[key] = nil }
            return
        }
        let orders = obj["orders"] as? [[String: Any]] ?? []
        let items = orders.compactMap { o -> ParcelItem? in
            guard (o["arrived"] as? Bool ?? false) else { return nil }
            let code = o["code"] as? String ?? ""
            guard !code.isEmpty else { return nil }
            let station = o["station"] as? String ?? ""
            let detail = o["detail"] as? String ?? ""
            let sub = [station.isEmpty ? "" : "已派送至 \(station)", detail]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            return ParcelItem(id: o["id"] as? String ?? code, code: code,
                              title: o["name"] as? String ?? "", detail: sub)
        }
        parcels[key] = ParcelsState(status: items.isEmpty ? "empty" : "items", items: items)
    }

    func applyGenericParcels(_ obj: [String: Any], key: String) {
        if let dbg = obj["debug"] as? String { parcelsDebug[key] = dbg }
        let state = obj["state"] as? String ?? "loading"
        switch state {
        case "items":
            let raw = obj["items"] as? [[String: Any]] ?? []
            let items = raw.compactMap { o -> ParcelItem? in
                let code = o["code"] as? String ?? ""
                guard !code.isEmpty else { return nil }
                return ParcelItem(id: code, code: code,
                                  title: o["title"] as? String ?? "",
                                  detail: o["detail"] as? String ?? "")
            }
            parcels[key] = ParcelsState(status: items.isEmpty ? "empty" : "items", items: items)
        case "empty":
            parcels[key] = ParcelsState(status: "empty", items: [])
        default:
            if parcels[key] != nil { parcels[key] = nil }
        }
    }

    /// A barcode image taller than it is wide is a sideways code: rotate it upright.
    /// (An upside-down 1D barcode still scans; a mirrored one would not, and
    /// rotation never mirrors.)
    private static func upright(_ image: UIImage) -> UIImage {
        guard image.size.height > image.size.width else { return image }
        let newSize = CGSize(width: image.size.height, height: image.size.width)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { context in
            context.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            context.cgContext.rotate(by: -.pi / 2)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2,
                                  width: image.size.width, height: image.size.height))
        }
    }
}

/// Receives parcel-scraper results posted from any frame of a parcels web view
/// (the Taobao pending page may render its list inside an iframe, where the
/// store's main-frame polling cannot see it).
final class ParcelsMessageProxy: NSObject, WKScriptMessageHandler {
    private weak var store: WebViewStore?
    private let key: String

    init(store: WebViewStore, key: String) {
        self.store = store
        self.key = key
    }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        guard let json = message.body as? String,
              let data = json.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        store?.applyGenericParcels(obj, key: key)
    }
}

// MARK: - Navigation / UI delegates

extension WebViewStore: WKNavigationDelegate, WKUIDelegate {
    /// Login flows (e.g. Taobao SMS verification) often continue through a
    /// new-window request (target=_blank / window.open). A bare WKWebView drops
    /// those, which looks like "no next step" — load them in the same view.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    /// After a web login, Pinduoduo tries to hand off to its app through a
    /// pinduoduo:// link (…/mdkd/package?tab=ID_CODE). A bare web view drops
    /// that navigation and the flow falls back to the login page; the Android
    /// original intercepts the link and loads the HTTPS page instead.
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, url.scheme == "pinduoduo" {
            // Convert the app-link hand-off back into the web page only once
            // the user is actually logged in. Before login the login page
            // probes the same link on its own; converting it then would
            // bounce between the login and package pages, so just drop it.
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                let authed = cookies.contains {
                    $0.domain.contains("pinduoduo")
                        && ($0.name == "PDDAccessToken" || $0.name == "pdd_user_id")
                }
                if authed {
                    var target = "https://m.pinduoduo.net" + url.path
                    if let query = url.query, !query.isEmpty { target += "?" + query }
                    if let https = URL(string: target) {
                        webView.load(URLRequest(url: https))
                    }
                }
                decisionHandler(.cancel)
            }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        recordNav(webView)
    }

    func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
        recordNav(webView)
    }

    /// The JD identity card sometimes ends up on the order-list host after a
    /// login detour; steer it back to the identity-code page (throttled).
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        recordNav(webView)
        guard let key = webViews.first(where: { $0.value === webView })?.key,
              let url = webView.url else { return }
        // Pinduoduo: a successful SMS login lands on the H5 home page
        // (/index.html), not back on the package page. If this card saw the
        // login page, steer it back to its package page (the original app
        // does exactly this).
        if url.host == "m.pinduoduo.net" {
            if url.path.contains("login") { pddSawLogin.insert(key) }
            if url.path == "/index.html", pddSawLogin.contains(key),
               !pddReturned.contains(key) {
                pddReturned.insert(key)
                let parts = key.split(separator: "#")
                if let platform = Platform.all.first(where: { $0.id == "pinduoduo" }),
                   parts.count == 2, let idx = Int(parts[1]),
                   platform.pages.indices.contains(idx) {
                    webView.load(URLRequest(url: platform.pages[idx].url))
                }
                return
            }
        }
        // JD identity guard.
        guard key == "jd#0",
              url.host == "trade.m.jd.com",
              Date().timeIntervalSince(lastIdentityRedirect) > 6,
              let identity = Platform.all.first(where: { $0.id == "jd" })?.pages.first
        else { return }
        lastIdentityRedirect = Date()
        webView.load(URLRequest(url: identity.url))
    }
}

/// SwiftUI wrapper around the shared, persistent WKWebView for one page.
struct WebView: UIViewRepresentable {
    let platform: Platform
    let pageIndex: Int
    @ObservedObject var store: WebViewStore

    func makeUIView(context: Context) -> WKWebView {
        store.webView(for: platform, pageIndex: pageIndex)
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
