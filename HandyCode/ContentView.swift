import SwiftUI
import UIKit

/// Our shell — top bar, bottom tab bar, brand-tinted background — hosting the
/// original HandyCode page controllers (TaobaoPageView / PddPageView /
/// JdPageView, vendored from xianhe51920/handycode's iOS implementation with
/// its full script asset set). All page logic — navigation policy, login
/// flows, in-page card projection, section refresh — is the original author's.
struct ContentView: View {
    @StateObject private var host = PageHost()
    @AppStorage("selectedPlatform") private var selectedID: String = "taobao"
    @Environment(\.colorScheme) private var colorScheme

    private var selectedPage: Int {
        PageHost.tabs.first(where: { $0.id == selectedID })?.page ?? 1
    }

    var body: some View {
        TabView(selection: $selectedID) {
            ForEach(PageHost.tabs, id: \.page) { tab in
                PlatformTab(tab: tab, host: host)
                    .tabItem { Label(tab.name, systemImage: tab.icon) }
                    .tag(tab.id)
            }
        }
        .onAppear {
            if !PageHost.tabs.contains(where: { $0.id == selectedID }) {
                selectedID = PageHost.tabs[0].id
            }
            host.setDark(colorScheme == .dark)
            host.handleUpgradeStamp()
        }
        .onChange(of: colorScheme) { _, scheme in
            host.setDark(scheme == .dark)
        }
        .confirmationDialog(
            "退出登录",
            isPresented: Binding(
                get: { host.pendingLogoutPage != nil },
                set: { if !$0 { host.pendingLogoutPage = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("退出并清除登录状态", role: .destructive) {
                if let page = host.pendingLogoutPage { host.performLogout(page) }
                host.pendingLogoutPage = nil
            }
            Button("取消", role: .cancel) { host.pendingLogoutPage = nil }
        } message: {
            Text("只清除当前平台在应用内的登录态，不影响其他平台。")
        }
        .confirmationDialog(
            "重置淘宝登录态？",
            isPresented: Binding(
                get: { host.pendingReset },
                set: { host.pendingReset = $0 }
            ),
            titleVisibility: .visible
        ) {
            Button("清除并重试", role: .destructive) {
                host.performResetTaobao()
                host.pendingReset = false
            }
            Button("取消", role: .cancel) { host.pendingReset = false }
        } message: {
            Text("只清除应用内淘宝和菜鸟的站点缓存与登录态，不影响拼多多和京东。清除后将自动重新加载淘宝页面。")
        }
    }
}

private struct PlatformTab: View {
    let tab: PageHost.Tab
    @ObservedObject var host: PageHost

    var body: some View {
        VStack(spacing: 12) {
            header
                .frame(height: 40)
            PageHostView(host: host, page: tab.page)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(
            LinearGradient(
                colors: [tab.accent.opacity(0.12), Color(.systemBackground)],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        )
        .onAppear { host.show(tab.page) }
        .onDisappear { host.pause(tab.page) }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: tab.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tab.accent, in: Circle())
            Text(tab.name)
                .font(.headline)
            Text("b45")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.ultraThinMaterial, in: Capsule())
            Spacer()
            Button {
                host.pendingLogoutPage = tab.page
            } label: {
                Text("退出登录")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .glassEffect(.regular.interactive(), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct PageHostView: UIViewRepresentable {
    let host: PageHost
    let page: Int

    func makeUIView(context: Context) -> UIView {
        host.view(for: page)
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// Owns the three vendored page views and wires their callbacks the way the
/// original MainViewController did: per-platform logout isolation through
/// SiteDataClearer, reset-then-reload, open-in-client actions, the upgrade
/// cache clear, and the scan-code brightness boost.
final class PageHost: ObservableObject {
    struct Tab {
        let page: Int
        let id: String
        let name: String
        let icon: String
        let accent: Color
    }

    static let tabs: [Tab] = [
        Tab(page: 1, id: "taobao", name: "淘宝", icon: "bag",
            accent: Color(red: 1.0, green: 0.42, blue: 0.0)),
        Tab(page: 2, id: "pdd", name: "拼多多", icon: "cart",
            accent: Color(red: 0.89, green: 0.16, blue: 0.20)),
        Tab(page: 3, id: "jd", name: "京东", icon: "box.truck",
            accent: Color(red: 0.85, green: 0.10, blue: 0.15))
    ]

    @Published var pendingLogoutPage: Int?
    @Published var pendingReset = false

    private var taobaoView: TaobaoPageView?
    private var pddView: PddPageView?
    private var jdView: JdPageView?
    private var dark = false
    private var currentPage = 0
    private var savedBrightness: CGFloat?
    private var freshLoadPending = false

    func view(for page: Int) -> UIView {
        switch page {
        case 1:
            if let taobaoView { return taobaoView }
            let view = TaobaoPageView()
            view.setDark(dark)
            if freshLoadPending { view.markUpgradeFreshLoad() }
            view.onRequestLogout = { [weak self] in self?.pendingLogoutPage = 1 }
            view.onRequestResetSite = { [weak self] in self?.pendingReset = true }
            view.onOpenTaobaoApp = {
                if let url = URL(string: UrlPolicy.taobaoEntry) {
                    UIApplication.shared.open(url, options: [:])
                }
            }
            taobaoView = view
            return view
        case 2:
            if let pddView { return pddView }
            let view = PddPageView()
            view.setDark(dark)
            view.onRequestLogout = { [weak self] in self?.pendingLogoutPage = 2 }
            view.onOpenClient = {
                if let url = URL(string: UrlPolicy.pddIdentityAppLink) {
                    UIApplication.shared.open(url, options: [:])
                }
            }
            pddView = view
            return view
        default:
            if let jdView { return jdView }
            let view = JdPageView()
            view.setDark(dark)
            view.onRequestLogout = { [weak self] in self?.pendingLogoutPage = 3 }
            jdView = view
            return view
        }
    }

    func setDark(_ dark: Bool) {
        self.dark = dark
        taobaoView?.setDark(dark)
        pddView?.setDark(dark)
        jdView?.setDark(dark)
    }

    func show(_ page: Int) {
        currentPage = page
        switch page {
        case 1: taobaoView?.showPage()
        case 2: pddView?.showPage()
        default: jdView?.showPage()
        }
        boostBrightness(for: page)
    }

    func pause(_ page: Int) {
        restoreBrightness()
        switch page {
        case 1: taobaoView?.pausePage()
        case 2: pddView?.idlePage()
        default: jdView?.pausePage()
        }
        if currentPage == page { currentPage = 0 }
    }

    func performLogout(_ page: Int) {
        SiteDataClearer.shared.clear(page: page) { [weak self] in
            guard let self else { return }
            switch page {
            case 1:
                self.taobaoView?.resetSessionView()
                if self.currentPage == 1 { self.taobaoView?.showPage() }
            case 2:
                self.pddView?.resetSessionView()
                if self.currentPage == 2 { self.pddView?.showPage() }
            default:
                self.jdView?.resetSessionView()
                if self.currentPage == 3 { self.jdView?.showPage() }
            }
        }
    }

    func performResetTaobao() {
        guard !SiteDataClearer.shared.isBusy else { return }
        _ = view(for: 1)
        taobaoView?.markUpgradeFreshLoad()
        SiteDataClearer.shared.clear(page: 1) { [weak self] in
            guard let self else { return }
            self.taobaoView?.resetSessionView()
            if self.currentPage == 1 { self.taobaoView?.showPage() }
        }
    }

    /// Mirrors the original app: a new build clears the HTTP cache once and
    /// asks the Taobao page to do one fresh load.
    func handleUpgradeStamp() {
        let key = "hcBuildStamp"
        guard UserDefaults.standard.string(forKey: key) != "b45" else { return }
        UserDefaults.standard.set("b45", forKey: key)
        SiteDataClearer.shared.clearHttpCache()
        if let taobaoView {
            taobaoView.markUpgradeFreshLoad()
        } else {
            freshLoadPending = true
        }
    }

    private func boostBrightness(for page: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.currentPage == page, self.savedBrightness == nil else { return }
            let check: (@escaping (Bool) -> Void) -> Void
            switch page {
            case 1: check = { self.taobaoView?.checkVisibleScanCode($0) ?? $0(false) }
            case 2: check = { self.pddView?.checkVisibleScanCode($0) ?? $0(false) }
            default: check = { self.jdView?.checkVisibleScanCode($0) ?? $0(false) }
            }
            check { visible in
                guard visible, UIScreen.main.brightness < 0.85 else { return }
                self.savedBrightness = UIScreen.main.brightness
                UIScreen.main.brightness = 0.85
            }
        }
    }

    private func restoreBrightness() {
        if let saved = savedBrightness {
            UIScreen.main.brightness = saved
            savedBrightness = nil
        }
    }
}
