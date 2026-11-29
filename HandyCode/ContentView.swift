import SwiftUI

/// Layout follows the original HandyCode release article: one page per platform,
/// identity-code card on top, pending-packages card below, each card refreshing
/// independently, platform switching in the bottom tab bar. Surfaces use iOS 26
/// Liquid Glass; the tab bar picks it up automatically.
struct ContentView: View {
    @StateObject private var store = WebViewStore()
    @AppStorage("selectedPlatform") private var selectedID: String = "taobao"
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
        .onAppear {
            // A tab stored by an older version may no longer exist (e.g. the merged Cainiao tab).
            if !Platform.all.contains(where: { $0.id == selectedID }) {
                selectedID = Platform.all[0].id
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

    private let headerHeight: CGFloat = 40
    private let cardSpacing: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            let totalWeight = platform.pages.reduce(0) { $0 + $1.weight }
            // Reserve room for the floating tab bar so the last card never
            // slides underneath it.
            let available = geo.size.height - headerHeight - cardSpacing * CGFloat(platform.pages.count) - 86
            VStack(spacing: cardSpacing) {
                header
                    .frame(height: headerHeight)
                ForEach(platform.pages.indices, id: \.self) { pageIndex in
                    SectionCardView(platform: platform, pageIndex: pageIndex, store: store)
                        .frame(height: available * platform.pages[pageIndex].weight / totalWeight)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
        .background(
            LinearGradient(
                colors: [platform.accent.opacity(0.12), Color(.systemBackground)],
                startPoint: .top,
                endPoint: .center
            )
            .ignoresSafeArea()
        )
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: platform.systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(platform.accent, in: Circle())
            Text(platform.name)
                .font(.headline)
            Text("b39")
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.ultraThinMaterial, in: Capsule())
            Spacer()
            if !platform.logoutDomains.isEmpty {
                Button(action: onLogout) {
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

}

private struct SectionCardView: View {
    let platform: Platform
    let pageIndex: Int
    @ObservedObject var store: WebViewStore
    @State private var showPage = false

    private var page: PlatformPage { platform.pages[pageIndex] }
    private var cardKey: String { "\(platform.id)#\(pageIndex)" }
    private var code: ExtractedCode? { store.codes[cardKey] ?? nil }
    private var parcelsState: ParcelsState? { store.parcels[cardKey] ?? nil }
    private var hasNative: Bool { code != nil || parcelsState != nil }
    private var nativeSig: String {
        (code?.sig ?? "") + "|" + (parcelsState.map { "\($0.items.count)-\($0.items.first?.code ?? "")" } ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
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
            .padding(.top, 10)
            .padding(.bottom, 8)
            ZStack {
                WebView(platform: platform, pageIndex: pageIndex, store: store)
                if let code, !showPage {
                    NativeCodePanel(code: code) { showPage = true }
                        .transition(.opacity)
                }
                if let parcelsState, !showPage {
                    ParcelListPanel(state: parcelsState) { showPage = true }
                        .transition(.opacity)
                }
                if platform.id == "pinduoduo", let nav = store.navDebug[cardKey] {
                    VStack {
                        Spacer()
                        HStack {
                            Text(nav)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
                            Spacer()
                        }
                    }
                    .padding(6)
                }
                if !page.parcels.isEmpty, parcelsState == nil, let dbg = store.parcelsDebug[cardKey] {
                    VStack {
                        Spacer()
                        HStack {
                            Text(dbg)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.9))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
                            Spacer()
                        }
                    }
                    .padding(6)
                }
                if showPage, hasNative {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Button(code != nil ? "看条码" : "看取件码") { showPage = false }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .glassEffect(.regular.interactive(), in: Capsule())
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onChange(of: nativeSig) { _, _ in showPage = false }
    }
}

/// The natively re-drawn barcode: white panel like the original app's cards,
/// phone number on top, barcode in the middle, code string and update note below.
private struct NativeCodePanel: View {
    let code: ExtractedCode
    let onShowPage: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            if !code.phone.isEmpty {
                Text(code.phone)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.black.opacity(0.55))
            }
            if let image = code.image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .padding(.horizontal, 4)
            } else {
                ProgressView()
                    .frame(maxHeight: 60)
            }
            if !code.code.isEmpty {
                Text(code.code)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(Color.black.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            HStack(alignment: .center) {
                Text(code.note)
                    .font(.caption2)
                    .foregroundStyle(Color.black.opacity(0.45))
                Spacer()
                Button("原页", action: onShowPage)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.blue)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }
}

/// The natively re-drawn pending-parcels list: pickup codes only,
/// none of the official page's banners, promos or extra navigation.
private struct ParcelListPanel: View {
    let state: ParcelsState
    let onShowPage: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(state.items.isEmpty ? "暂无待取包裹" : "待取件 \(state.items.count) 个")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.black.opacity(0.5))
                Spacer()
                Button("原页", action: onShowPage)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.blue)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 4)
            if state.items.isEmpty {
                Spacer()
                Image(systemName: "shippingbox")
                    .font(.system(size: 30))
                    .foregroundStyle(Color.black.opacity(0.25))
                Text("包裹到了这里会显示取件码")
                    .font(.caption)
                    .foregroundStyle(Color.black.opacity(0.4))
                    .padding(.top, 8)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(state.items) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.code)
                                    .font(.system(.title3, design: .monospaced).weight(.bold))
                                    .foregroundStyle(Color.black.opacity(0.9))
                                if !item.title.isEmpty {
                                    Text(item.title)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(Color.black.opacity(0.6))
                                        .lineLimit(1)
                                }
                                if !item.detail.isEmpty {
                                    Text(item.detail)
                                        .font(.caption2)
                                        .foregroundStyle(Color.black.opacity(0.45))
                                        .lineLimit(2)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            if item.id != state.items.last?.id {
                                Divider().padding(.leading, 14)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }
}
