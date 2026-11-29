import SwiftUI
import WebKit

/// Owns one persistent WKWebView per platform so switching tabs never loses a page or its login session.
final class WebViewStore: ObservableObject {
    private var webViews: [String: WKWebView] = [:]
    private var loadedURLs: [String: URL] = [:]
    private let navigationDelegate = NavigationDelegate()

    func webView(for platform: Platform) -> WKWebView {
        if let existing = webViews[platform.id] { return existing }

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
        webViews[platform.id] = webView
        return webView
    }

    func loadIfNeeded(_ webView: WKWebView, platformID: String, url: URL) {
        guard loadedURLs[platformID] != url else { return }
        loadedURLs[platformID] = url
        webView.load(URLRequest(url: url))
    }

    /// Clears only this platform's cookies and website data, then returns to its entry page.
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

        if let webView = webViews[platform.id] {
            loadedURLs[platform.id] = nil
            loadIfNeeded(webView, platformID: platform.id, url: platform.pages[0].url)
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
    let pageURL: URL
    @ObservedObject var store: WebViewStore

    func makeUIView(context: Context) -> WKWebView {
        let webView = store.webView(for: platform)
        store.loadIfNeeded(webView, platformID: platform.id, url: pageURL)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        store.loadIfNeeded(webView, platformID: platform.id, url: pageURL)
    }
}
