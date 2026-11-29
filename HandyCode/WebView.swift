import SwiftUI
import WebKit

/// Owns one persistent WKWebView per platform section (card), so every card on a
/// platform page stays alive and keeps its login session while switching tabs.
final class WebViewStore: ObservableObject {
    private var webViews: [String: WKWebView] = [:]
    private var loadedURLs: [String: URL] = [:]
    private let navigationDelegate = NavigationDelegate()

    private func key(platform: Platform, pageIndex: Int) -> String {
        "\(platform.id)#\(pageIndex)"
    }

    func webView(for platform: Platform, pageIndex: Int) -> WKWebView {
        let key = key(platform: platform, pageIndex: pageIndex)
        if let existing = webViews[key] { return existing }

        let config = WKWebViewConfiguration()
        // The default store persists cookies and local storage across launches, like the Android WebView data directory.
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true

        if platform.injectPddSameOrigin,
           let scriptURL = Bundle.main.url(forResource: "pdd-same-origin", withExtension: "js"),
           let source = try? String(contentsOf: scriptURL, encoding: .utf8) {
            // Same script as the Android build: rewrites api.pinduoduo.com calls to the official
            // same-origin /proxy/api route before the page's own bundle runs, so web login sticks.
            let script = WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
            config.userContentController.addUserScript(script)
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = navigationDelegate
        webView.allowsBackForwardNavigationGestures = true
        webViews[key] = webView
        return webView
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

final class NavigationDelegate: NSObject, WKNavigationDelegate {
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
