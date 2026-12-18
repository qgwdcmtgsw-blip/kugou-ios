import SwiftUI

struct MineView: View {
    @EnvironmentObject var store: Store
    var onLogin: () -> Void

    @State private var mine: [Tile] = []
    @State private var loaded = false

    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    statRow
                    mineBlock
                    recentBlock
                    actionBlock
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 96)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("我的").font(.system(size: 15, weight: .semibold)).foregroundColor(T.text)
                }
            }
            .onAppear {
                if store.loggedIn && !loaded { loadMine() }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var hero: some View {
        HStack(spacing: 14) {
            if store.avatar.isEmpty {
                Circle().fill(T.fill).frame(width: 62, height: 62)
                    .overlay(Image(systemName: "person.fill").foregroundColor(T.sub))
            } else {
                KCover(url: store.avatar, size: 62, radius: 31)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(store.loggedIn ? (store.nickname.isEmpty ? "已登录" : store.nickname) : "未登录")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(T.text)
                    .lineLimit(1)
                Text(store.loggedIn ? "uid \(store.userId)" : "点右边登录，同步我的歌单")
                    .font(.system(size: 11)).foregroundColor(T.dim)
            }
            Spacer()
            Button { onLogin() } label: {
                Text(store.loggedIn ? "切换" : "登录")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(T.accent)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .overlay(Capsule().stroke(T.accent.opacity(0.5), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .kCard(16)
    }

    private var statRow: some View {
        HStack(spacing: 10) {
            stat("\(store.favHashes.count)", "收藏")
            stat("\(mine.count)", "我的歌单")
            stat("\(playerCount())", "队列")
        }
    }

    private func playerCount() -> Int {
        Player.shared.current == nil ? 0 : 1
    }

    private func stat(_ n: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(n).font(.system(size: 17, weight: .bold)).foregroundColor(T.text)
            Text(label).font(.system(size: 11)).foregroundColor(T.dim)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .kCard(14)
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
            if store.loggedIn && mine.isEmpty {
                Hint(text: loaded ? "没拉到歌单" : "读取中…")
            } else if !store.loggedIn {
                Hint(text: "登录后这里会列出你创建和收藏的歌单")
            } else {
                LazyVGrid(columns: cols, spacing: 18) {
                    ForEach(mine) { t in
                        NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                            TileCard(tile: t)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var recentBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("最近播放").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                Spacer()
                if !store.recent.isEmpty {
                    Button { store.clearRecent() } label: {
                        Text("清空").font(.system(size: 12)).foregroundColor(T.dim)
                    }
                    .buttonStyle(.plain)
                }
            }
            if store.recent.isEmpty {
                Hint(text: "放过歌之后这里会有记录")
            } else {
                let list = Array(store.recent.prefix(8))
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        SongRow(song: s, index: i, songs: list)
                    }
                }
                .padding(10)
                .kCard(14)
            }
        }
    }

    private var actionBlock: some View {
        VStack(spacing: 0) {
            NavigationLink(destination: DownloadsView()) {
                row("arrow.down.circle", store.downloads.isEmpty ? "本地音乐" : "本地音乐（\(store.downloads.count)）")
            }
            .buttonStyle(.plain)
            Divider().background(T.line).padding(.leading, 48)
            NavigationLink(destination: SettingsView()) {
                row("gearshape", "设置")
            }
            .buttonStyle(.plain)
            Divider().background(T.line).padding(.leading, 48)
            NavigationLink(destination: AboutView()) {
                row("info.circle", "关于")
            }
            .buttonStyle(.plain)
        }
        .kCard(14)
    }

    private func row(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 15)).foregroundColor(T.accent).frame(width: 22)
            Text(title).font(.system(size: 14)).foregroundColor(T.text)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(T.sub)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private func loadMine() {
        Api.shared.myPlaylists { list in
            mine = list
            loaded = true
        }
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
                    Text("接口地址").font(.system(size: 12)).foregroundColor(T.dim)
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
                            .padding(.vertical, 11)
                            .background(T.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                .kCard(14)

                VStack(alignment: .leading, spacing: 8) {
                    Text("外观").font(.system(size: 12)).foregroundColor(T.dim)
                    Picker("", selection: $theme) {
                        Text("跟随系统").tag("auto")
                        Text("浅色").tag("light")
                        Text("深色").tag("dark")
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: theme) { v in store.theme = v }
                }
                .padding(14)
                .kCard(14)

                VStack(alignment: .leading, spacing: 8) {
                    Text("音质").font(.system(size: 12)).foregroundColor(T.dim)
                    Picker("", selection: $quality) {
                        Text("自动").tag("auto")
                        Text("128K").tag("128")
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: quality) { v in store.quality = v }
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
            }
            .padding(16)
            .padding(.bottom, 90)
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
}

struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("青岑音乐").font(.system(size: 20, weight: .bold)).foregroundColor(T.text)
                Text("自用的第三方音乐客户端，接口走自建 KuGouMusicApi。登录态、收藏只存本机。")
                    .font(.system(size: 12)).foregroundColor(T.dim)
                Text("版本 0.4.1").font(.system(size: 12)).foregroundColor(T.sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }
}
