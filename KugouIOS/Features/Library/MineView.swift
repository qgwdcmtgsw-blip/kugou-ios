import SwiftUI

struct MineView: View {
    @EnvironmentObject var store: Store
    var onLogin: () -> Void
    /// 点「排行榜」这类 Tab 页入口时切 Tab
    var onTab: (Int) -> Void = { _ in }

    @State private var mine: [Tile] = []
    @State private var loaded = false

    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PageHeader(title: "我的", inset: 0) {
                        NavigationLink(destination: SettingsView()) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(T.dim)
                                .frame(width: 38, height: 38)
                                .background(T.fill, in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    themeCard
                    hero
                    chipRows
                    recentBlock
                    mineBlock
                    apiEntryCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 156)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarHidden(true)
            .onAppear {
                if store.loggedIn && !loaded { loadMine() }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    // MARK: 外观主题（对齐飞牛：主题卡放在最上面）

    /// 开发者入口：254 个上游接口都能在 App 里逐个调用
    private var apiEntryCard: some View {
        NavigationLink(destination: ApiConsoleView()) {
            HStack(spacing: 12) {
                Image(systemName: "terminal.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(T.accent)
                    .frame(width: 36, height: 36)
                    .background(T.accentSoft, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("API 控制台")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(T.text)
                    Text("\(ApiCatalog.count) 个上游接口，可逐个调用")
                        .font(.system(size: 11))
                        .foregroundColor(T.sub)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(T.sub)
            }
            .padding(14)
            .kCard(14)
        }
        .buttonStyle(.plain)
    }

    private var themeCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 12))
                    .foregroundColor(T.accent)
                Text("外观主题").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
            }
            KSegmented(labels: ["跟随系统", "浅色", "深色"],
                       tags: ["auto", "light", "dark"],
                       selection: Binding(
                        get: { store.theme },
                        set: { store.theme = $0 }
                       ))
            Text("白天用浅色更通透，夜间用深色更护眼；选「跟随系统」会随手机外观自动切换。")
                .font(.system(size: 10))
                .foregroundColor(T.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(14)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                if store.avatar.isEmpty {
                    Circle().fill(Color.white.opacity(0.16)).frame(width: 66, height: 66)
                        .overlay(Image(systemName: "person.fill").font(.system(size: 24)).foregroundColor(.white.opacity(0.85)))
                } else {
                    KCover(url: store.avatar, size: 66, radius: 33)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.loggedIn ? (store.nickname.isEmpty ? "已登录" : store.nickname) : "未登录")
                        .font(.system(size: 21, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(store.loggedIn ? "uid \(store.userId)" : "登录后同步歌单与收藏")
                        .font(.system(size: 11.5))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button { onLogin() } label: {
                    Text(store.loggedIn ? "切换" : "登录")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.18), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 0) {
                heroStat("\(store.favHashes.count)", "收藏")
                Rectangle().fill(Color.white.opacity(0.16)).frame(width: 1, height: 22)
                heroStat("\(store.downloads.count)", "已下载")
                Rectangle().fill(Color.white.opacity(0.16)).frame(width: 1, height: 22)
                heroStat("\(store.recent.count)", "最近播放")
            }
        }
        .padding(16)
        .background(
            ZStack {
                T.brandGradient
                LinearGradient(colors: [Color.black.opacity(0.26), Color.black.opacity(0.04)],
                               startPoint: .bottom, endPoint: .top)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: T.r.card, style: .continuous))
        .shadow(color: T.accent.opacity(0.22), radius: 18, y: 8)
    }

    private func heroStat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 15, weight: .heavy)).foregroundColor(.white)
            Text(label).font(.system(size: 10.5)).foregroundColor(.white.opacity(0.62))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 两行快捷 chips（对齐飞牛的按钮排布）

    private var chipRows: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                NavigationLink(destination: DownloadsView()) {
                    mineChip("music.note", store.downloads.isEmpty ? "本地歌曲" : "本地歌曲 \(store.downloads.count)")
                }
                .buttonStyle(.plain)
                NavigationLink(destination: RecentView()) {
                    mineChip("clock.arrow.circlepath", "播放历史")
                }
                .buttonStyle(.plain)
                NavigationLink(destination: FavoritesView()) {
                    mineChip("heart", "我的收藏 \(store.favHashes.count)")
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                Button { onTab(1) } label: {
                    mineChip("chart.bar", "排行榜")
                }
                .buttonStyle(.plain)
                NavigationLink(destination: AllPlaylistsView()) {
                    mineChip("square.grid.2x2", "歌单广场")
                }
                .buttonStyle(.plain)
                NavigationLink(destination: SettingsView()) {
                    mineChip("gearshape", "设置")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func mineChip(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
        }
        .foregroundColor(T.dim)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(T.card, in: Capsule())
    }

    /// 线上歌单 + 本机收藏的歌单（按 id 去重）
    private var mergedMine: [Tile] {
        var seen = Set<String>()
        var out: [Tile] = []
        for t in mine { seen.insert(t.id); out.append(t) }
        for f in store.favPlaylists where !seen.contains(f.id) {
            seen.insert(f.id)
            out.append(Tile(id: f.id, name: f.name, cover: f.cover, sub: "", kind: 1))
        }
        return out
    }

    private var mineBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("我的歌单").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                Spacer()
                if !store.loggedIn {
                    Button("登录查看") { onLogin() }
                        .font(.system(size: 12)).foregroundColor(T.accent)
                }
            }
            if mergedMine.isEmpty {
                Hint(text: store.loggedIn ? (loaded ? "没拉到歌单" : "读取中…") : "登录后这里会列出你创建和收藏的歌单")
            } else {
                LazyVGrid(columns: cols, spacing: 18) {
                    ForEach(mergedMine) { t in
                        NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                            TileCard(tile: t)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: 最近听过（对齐飞牛的横滑卡 + 播放全部）

    private var recentBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("最近听过").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                Spacer()
                if !store.recent.isEmpty {
                    NavigationLink(destination: RecentView()) {
                        Text("全部").font(.system(size: 12)).foregroundColor(T.dim)
                    }
                    .buttonStyle(.plain)
                    Button { Player.shared.play(store.recent, at: 0, from: "最近听过") } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "play.fill").font(.system(size: 9))
                            Text("播放全部").font(.system(size: 12))
                        }
                        .foregroundColor(T.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
            if store.recent.isEmpty {
                Hint(text: "放过歌之后这里会有记录")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        let list = Array(store.recent.prefix(10))
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                            Button { Player.shared.play(list, at: i, from: "最近听过") } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    KCover(url: s.cover, size: 92, radius: 12)
                                    Text(s.name)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(T.text)
                                        .lineLimit(1)
                                    Text(s.singer)
                                        .font(.system(size: 10))
                                        .foregroundColor(T.sub)
                                        .lineLimit(1)
                                }
                                .frame(width: 92, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func loadMine() {
        Api.shared.myPlaylists { list in
            mine = list
            loaded = true
        }
    }
}

// MARK: - 我的收藏（本地收藏的歌，按 hash 存）

struct FavoritesView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var player: Player
    @StateObject private var sel = SelectModel()

    private var list: [Song] {
        store.recent.filter { store.favHashes.contains($0.hash) }
    }
    private var pickedSongs: [Song] { list.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if store.favHashes.isEmpty {
                    Hint(text: "还没收藏歌。歌曲行的爱心就是收藏")
                } else if list.isEmpty {
                    Hint(text: "收藏过 \(store.favHashes.count) 首，但本机只留了最近播放的歌信息\n放过这些歌之后会显示在这里")
                } else {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        SongRow(
                            song: s,
                            index: i,
                            songs: list,
                            large: true,
                            selecting: sel.selecting,
                            selected: sel.picked.contains(s.hash),
                            onToggleSelect: { sel.toggle(s.hash) }
                        )
                        .padding(.leading, 16)
                        .padding(.trailing, 16)
                    }
                }
            }
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("我的收藏")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                SelectToolbar(sel: sel, allSongs: list) {
                    player.play(list, at: 0, from: "我的收藏")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if sel.selecting {
                SelectActionBar(pickedSongs: pickedSongs) { sel.close() }
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.22), value: sel.selecting)
        .onChange(of: sel.selecting) { v in Player.shared.miniBarHidden = v }
        .onDisappear { Player.shared.miniBarHidden = false }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var base = ""
    @State private var quality = "auto"
    @State private var theme = "auto"

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("接口地址")
                    TextField("https://kgg.cunc.top", text: $base)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 13))
                        .padding(12)
                        .background(T.fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundColor(T.text)
                    Button {
                        store.baseUrl = base.trimmingCharacters(in: .whitespaces)
                    } label: {
                        Text("保存").font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(T.brandGradient, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .kCard(14)

                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("外观")
                    KSegmented(labels: ["跟随系统", "浅色", "深色"],
                               tags: ["auto", "light", "dark"],
                               selection: $theme)
                        .onChange(of: theme) { v in store.theme = v }
                }
                .padding(14)
                .kCard(14)

                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("音质")
                    KSegmented(labels: ["自动", "128K", "320K", "无损"],
                               tags: ["auto", "128", "320", "flac"],
                               selection: $quality)
                        .onChange(of: quality) { v in
                            store.quality = v
                            Player.shared.reloadCurrent(keepPosition: true)
                        }
                }
                .padding(14)
                .kCard(14)

                if store.loggedIn {
                    Button {
                        store.logout()
                    } label: {
                        Text("退出登录").font(.system(size: 14)).foregroundColor(.red)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(T.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                NavigationLink(destination: AboutView()) {
                    HStack {
                        Text("关于").font(.system(size: 14)).foregroundColor(T.text)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(T.sub)
                    }
                    .padding(14)
                    .kCard(14)
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            base = store.baseUrl
            quality = store.quality
            theme = store.theme
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(T.accent).frame(width: 3, height: 11)
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(T.dim)
        }
    }
}

struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("青岑音乐").font(.system(size: 20, weight: .bold)).foregroundColor(T.text)
                Text("自用的第三方音乐客户端，接口走自建 KuGouMusicApi。登录态、收藏只存本机。")
                    .font(.system(size: 12)).foregroundColor(T.dim)
                Text("版本 \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"))")
                    .font(.system(size: 12)).foregroundColor(T.sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }
}
