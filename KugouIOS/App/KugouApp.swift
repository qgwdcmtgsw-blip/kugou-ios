import SwiftUI
import UIKit
import Nuke
import SwiftUIIntrospect

@main
struct KugouApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var player = Player.shared

    init() {
        // 封面图缓存：内存 300 张 / 200MB，磁盘缓存由 Nuke 默认落在 Caches 目录
        ImageCache.shared.countLimit = 300
        ImageCache.shared.costLimit = 200 * 1024 * 1024
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(player)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var player: Player
    @State private var tab = 0
    @State private var showLogin = false

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $tab) {
                HomeView(onTab: { tab = $0 })
                    .tabItem { Label("推荐", systemImage: "square.grid.2x2.fill") }
                    .tag(0)
                RankView()
                    .tabItem { Label("排行", systemImage: "chart.bar.fill") }
                    .tag(1)
                SearchView(onTab: { tab = $0 })
                    .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                    .tag(2)
                MineView(onLogin: { showLogin = true }, onTab: { tab = $0 })
                    .tabItem { Label("我的", systemImage: "person.fill") }
                    .tag(3)
            }
            .accentColor(T.accent)
            // 去掉 tab bar 顶部那条系统灰线：深色下很显眼，也和悬浮迷你条打架
            .introspect(.tabView, on: .iOS(.v16, .v17, .v18, .v26)) { controller in
                let appearance = UITabBarAppearance()
                appearance.configureWithDefaultBackground()
                appearance.shadowColor = .clear
                controller.tabBar.standardAppearance = appearance
                controller.tabBar.scrollEdgeAppearance = appearance
            }
            .sheet(isPresented: $showLogin) { LoginView() }

            if player.current != nil && !player.miniBarHidden {
                MiniBar()
                    .padding(.horizontal, 10)
                    .padding(.bottom, 66)
                    // 播放页展开时，迷你条往下缩走，视觉上"变大成整页"
                    .scaleEffect(player.showFull ? 0.92 : 1, anchor: .bottom)
                    .opacity(player.showFull ? 0 : 1)
                    .allowsHitTesting(!player.showFull)
                    .transition(.opacity)
            }

            // 播放页改成同一窗口内的浮层：只有这样才能做展开动画，
            // fullScreenCover 是独立 presentation，动效和几何都连不起来。
            if player.showFull {
                PlayerView(onClose: {
                    // 收起前把浮层状态清干净，下次打开不会带着上次的面板
                    player.showQueue = false
                    player.showLyricSettings = false
                    player.showComments = false
                    player.showFull = false
                })
                    .zIndex(30)
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.92, anchor: .bottom).combined(with: .opacity),
                        removal: .scale(scale: 0.96, anchor: .bottom).combined(with: .opacity)
                    ))
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.88), value: player.showFull)
        // 播放页是深色打底，状态栏要跟着转深色，否则白字压在封面上看不见
        .preferredColorScheme(player.showFull
                             ? ColorScheme.dark
                             : (store.theme == "dark" ? .dark : (store.theme == "light" ? .light : nil)))
        .onAppear {
            if !store.loggedIn { showLogin = true }
        }
        // 锁屏 / 灵动岛 / 小组件统一用 kugemusic://song/<hash> 唤回本 App，
        // 回到前台后直接展开播放页
        .onOpenURL { url in
            guard url.scheme == "kugemusic" else { return }
            if player.current != nil { player.showFull = true }
        }
    }
}
