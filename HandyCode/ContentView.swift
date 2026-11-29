import SwiftUI

struct ContentView: View {
    @StateObject private var store = WebViewStore()
    @AppStorage("selectedPlatform") private var selectedID: String = "cainiao"
    @State private var segmentSelections: [String: Int] = [:]
    @State private var logoutTarget: Platform?

    var body: some View {
        TabView(selection: $selectedID) {
            ForEach(Platform.all) { platform in
                platformView(platform)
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

    @ViewBuilder
    private func platformView(_ platform: Platform) -> some View {
        let segment = Binding<Int>(
            get: { segmentSelections[platform.id] ?? 0 },
            set: { segmentSelections[platform.id] = $0 }
        )
        let pageIndex = min(segment.wrappedValue, platform.pages.count - 1)

        NavigationStack {
            VStack(spacing: 0) {
                if platform.pages.count > 1 {
                    Picker("", selection: segment) {
                        ForEach(platform.pages.indices, id: \.self) { index in
                            Text(platform.pages[index].title).tag(index)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(8)
                }
                WebView(platform: platform, pageURL: platform.pages[pageIndex].url, store: store)
            }
            .navigationTitle(platform.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        store.webView(for: platform).reload()
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                    Spacer()
                    if !platform.logoutDomains.isEmpty {
                        Button(role: .destructive) {
                            logoutTarget = platform
                        } label: {
                            Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                }
            }
        }
    }
}
