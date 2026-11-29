import SwiftUI

/// Layout follows the original HandyCode release article: one page per platform,
/// identity-code card on top, pending-packages card below, each card refreshing
/// independently, platform switching in the bottom tab bar. Surfaces use iOS 26
/// Liquid Glass; the tab bar picks it up automatically.
struct ContentView: View {
    @StateObject private var store = WebViewStore()
    @AppStorage("selectedPlatform") private var selectedID: String = "cainiao"
    @State private var logoutTarget: Platform?

    var body: some View {
        TabView(selection: $selectedID) {
            ForEach(Platform.all) { platform in
                PlatformPageView(platform: platform, store: store) {
                    logoutTarget = platform
                }
                .tabItem { Label(platform.name, systemImage: platform.systemImage) }
                .tag(platform.id)
            }
        }
        .confirmationDialog(
            "退出登录",
            isPresented: Binding(
                get: { logoutTarget != nil },
                set: { if !$0 { logoutTarget = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("退出并清除登录状态", role: .destructive) {
                if let platform = logoutTarget { store.logout(platform: platform) }
                logoutTarget = nil
            }
            Button("取消", role: .cancel) { logoutTarget = nil }
        } message: {
            Text("会清除该平台在本应用内的 Cookie 和网页数据，下次打开需要重新登录。")
        }
    }
}

private struct PlatformPageView: View {
    let platform: Platform
    @ObservedObject var store: WebViewStore
    let onLogout: () -> Void

    private let headerHeight: CGFloat = 44
    private let cardSpacing: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let available = geo.size.height - headerHeight - cardSpacing
            VStack(spacing: cardSpacing) {
                header
                    .frame(height: headerHeight)
                if platform.pages.count > 1 {
                    sectionCard(pageIndex: 0)
                        .frame(height: available * 0.44)
                    sectionCard(pageIndex: 1)
                } else {
                    sectionCard(pageIndex: 0)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
        .background(
            LinearGradient(
                colors: [platform.accent.opacity(0.16), Color(.systemBackground)],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        )
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: platform.systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(platform.accent, in: Circle())
            Text(platform.name)
                .font(.title3.weight(.bold))
            Spacer()
            if !platform.logoutDomains.isEmpty {
                Button(action: onLogout) {
                    Text("退出登录")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .glassEffect(.regular.interactive(), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func sectionCard(pageIndex: Int) -> some View {
        let page = platform.pages[pageIndex]
        return VStack(spacing: 0) {
            HStack {
                Text(page.title)
                    .font(.headline)
                Spacer()
                Button {
                    store.reload(platform: platform, pageIndex: pageIndex)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 30, height: 30)
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("刷新\(page.title)")
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)
            WebView(platform: platform, pageIndex: pageIndex, store: store)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
        }
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
