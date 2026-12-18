import SwiftUI

@main
struct KugouApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var player = Player.shared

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
            .sheet(isPresented: $showLogin) { LoginView() }

            if player.current != nil && !player.miniBarHidden {
                MiniBar()
                    .padding(.horizontal, 10)
                    .padding(.bottom, 54)
                    .transition(.opacity)
            }
        }
        .fullScreenCover(isPresented: $player.showFull) { PlayerView() }
        .preferredColorScheme(store.theme == "dark" ? .dark : (store.theme == "light" ? .light : nil))
        .onAppear {
            if !store.loggedIn { showLogin = true }
        }
    }
}
