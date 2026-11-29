import SwiftUI
import WebKit

/// Owns one persistent WKWebView per platform section (card), so every card on a
/// platform page stays alive and keeps its login session while switching tabs.
/// Also serves as the web views' navigation/UI delegate: login flows that try to
/// open a step in a new window are loaded in place instead of being dropped.
final class WebViewStore: NSObject, ObservableObject {
    private var webViews: [String: WKWebView] = [:]
    private var loadedURLs: [String: URL] = [:]
    private var jdWebViewIDs: Set<ObjectIdentifier> = []
    private var jdTimers: [String: Timer] = [:]

    private func key(platform: Platform, pageIndex: Int) -> String {
        "\(platform.id)#\(pageIndex)"
    }

    private lazy var jdIdentityScript: String? = {
        guard let url = Bundle.main.url(forResource: "jd-identity", withExtension: "js") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }()

    func webView(for platform: Platform, pageIndex: Int) -> WKWebView {
        let key = key(platform: platform, pageIndex: pageIndex)
        if let existing = webViews[key] { return existing }

        let config = WKWebViewConfiguration()
        // The default store persists cookies and local storage across launches, like the Android WebView data directory.
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        // Login pages open verification steps via window.open; let those reach the UI delegate.
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        if platform.injectPddSameOrigin,
           let scriptURL = Bundle.main.url(forResource: "pdd-same-origin", withExtension: "js"),
           let source = try? String(contentsOf: scriptURL, encoding: .utf8) {
            // Same script as the Android build: rewrites api.pinduoduo.com calls to the official
            // same-origin /proxy/api route before the page's own bundle runs, so web login sticks.
            let script = WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
            config.userContentController.addUserScript(script)
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webViews[key] = webView

        if platform.pages[pageIndex].injectJdIdentity {
            jdWebViewIDs.insert(ObjectIdentifier(webView))
            startJdPolling(key: key, webView: webView)
        }
        return webView
    }

    /// The official JD identity page renders its code sideways. The original app's
    /// jd-identity.js re-presents it upright, but only refreshes when snapshot() is
    /// called, so poll it — and re-inject if the page reloaded without it.
    private func startJdPolling(key: String, webView: WKWebView) {
        guard jdTimers[key] == nil, let script = jdIdentityScript else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak webView] _ in
            guard let webView else { return }
            webView.evaluateJavaScript("window.HandyJdIdentity ? 'yes' : 'no'") { result, _ in
                if (result as? String) == "yes" {
                    webView.evaluateJavaScript("window.HandyJdIdentity.snapshot()")
                } else if webView.url?.host == "convenient-h5.jd.com", webView.url?.path == "/identityCode" {
                    webView.evaluateJavaScript(script)
                }
            }
        }
        jdTimers[key] = timer
    }

    func loadIfNeeded(_ webView: WKWebView, key: String, url: URL) {
        guard loadedURLs[key] != url else { return }
        loadedURLs[key] = url
        webView.load(URLRequest(url: url))
    }

    func reload(platform: Platform, pageIndex: Int) {
        webView(for: platform, pageIndex: pageIndex).reload()
    }

    /// Clears only this platform's cookies and website data, then reloads its cards.
    func logout(platform: Platform) {
        let dataStore = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()

        dataStore.fetchDataRecords(ofTypes: types) { records in
            let targets = records.filter { record in
                platform.logoutDomains.contains { domain in
                    record.displayName == domain || record.displayName.hasSuffix("." + domain)
                }
            }
            dataStore.removeData(ofTypes: types, for: targets) {}
        }
        dataStore.httpCookieStore.getAllCookies { cookies in
            for cookie in cookies where platform.logoutDomains.contains(where: { domain in
                cookie.domain == domain || cookie.domain.hasSuffix("." + domain)
            }) {
                dataStore.httpCookieStore.delete(cookie)
            }
        }

        for pageIndex in platform.pages.indices {
            let key = key(platform: platform, pageIndex: pageIndex)
            guard let webView = webViews[key] else { continue }
            loadedURLs[key] = nil
            loadIfNeeded(webView, key: key, url: platform.pages[pageIndex].url)
        }
    }
}

extension WebViewStore: WKNavigationDelegate {
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url,
              let scheme = url.scheme?.lowercased() else {
            decisionHandler(.cancel)
            return
        }
        // Hand app schemes (official app deep links etc.) to the system instead of failing inside the web view.
        if !["http", "https", "about", "data", "blob"].contains(scheme) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}

extension WebViewStore: WKUIDelegate {
    /// A link or script that asks for a new window (target=_blank / window.open) would
    /// silently go nowhere without this; load it in the same web view instead.
    /// Taobao's SMS login depends on this to advance past the verification step.
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }
}

struct WebView: UIViewRepresentable {
    let platform: Platform
    let pageIndex: Int
    @ObservedObject var store: WebViewStore

    func makeUIView(context: Context) -> WKWebView {
        let webView = store.webView(for: platform, pageIndex: pageIndex)
        store.loadIfNeeded(webView, key: "\(platform.id)#\(pageIndex)", url: platform.pages[pageIndex].url)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        store.loadIfNeeded(webView, key: "\(platform.id)#\(pageIndex)", url: platform.pages[pageIndex].url)
    }
}
