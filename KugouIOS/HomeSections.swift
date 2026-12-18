import SwiftUI
import UIKit

// MARK: - 首页英雄图（轮播）

struct HeroCarousel: View {
    let items: [BannerItem]
    @State private var idx = 0

    private let timer = Timer.publish(every: 4, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $idx) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, b in
                    Group {
                        if b.albumId.isEmpty {
                            HeroCell(item: b)
                                .onTapGesture {
                                    guard let u = URL(string: b.link) else { return }
                                    UIApplication.shared.open(u)
                                }
                        } else {
                            NavigationLink(destination: AlbumView(album: Album(
                                id: b.albumId, name: b.title, cover: b.image,
                                singer: "", date: "", count: 0
                            ))) {
                                HeroCell(item: b)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
            .frame(height: 152)

            if items.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<items.count, id: \.self) { i in
                        Capsule()
                            .fill(i == idx ? Color.white : Color.white.opacity(0.45))
                            .frame(width: i == idx ? 14 : 5, height: 4)
                    }
                }
                .padding(.bottom, 10)
            }
        }
        .onReceive(timer) { _ in
            guard items.count > 1 else { return }
            withAnimation(.easeInOut(duration: 0.35)) {
                idx = (idx + 1) % items.count
            }
        }
    }
}

private struct HeroCell: View {
    let item: BannerItem

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: URL(string: item.image),
                       transaction: .init(animation: .easeOut(duration: 0.2))) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFill()
                default:
                    T.fill
                }
            }
            LinearGradient(colors: [.clear, .black.opacity(0.6)],
                           startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text("新专辑 · 点按查看")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.85))
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 152)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }
}

// MARK: - 播放历史（对齐飞牛的「播放历史」入口）

struct RecentView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: Store

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if store.recent.isEmpty {
                    Hint(text: "还没有播放记录，随便点一首歌就有了")
                } else {
                    let list = store.recent
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        SongRow(song: s, index: i, songs: list)
                            .padding(.leading, 22)
                            .padding(.trailing, 16)
                    }
                }
            }
            .padding(.bottom, 96)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("播放历史")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 14) {
                    if !store.recent.isEmpty {
                        Button { store.clearRecent() } label: {
                            Image(systemName: "trash").foregroundColor(T.dim)
                        }
                    }
                    Button { player.play(store.recent, at: 0, from: "播放历史") } label: {
                        Image(systemName: "play.fill").foregroundColor(T.accent)
                    }
                    .disabled(store.recent.isEmpty)
                }
            }
        }
    }
}

// MARK: - 新歌速递

struct NewSongsView: View {
    @EnvironmentObject var player: Player
    @State private var songs: [Song] = []
    @State private var page = 1
    @State private var loading = false
    @State private var end = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                    SongRow(song: s, index: i, songs: songs)
                        .padding(.leading, 22)
                        .padding(.trailing, 16)
                }
                if !songs.isEmpty, !end {
                    Button { page += 1; load() } label: {
                        Text(loading ? "加载中…" : "加载更多")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(T.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                }
            }
            if songs.isEmpty { Hint(text: loading ? "加载中…" : "没拉到新歌") }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("新歌速递")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { player.play(songs, at: 0, from: "新歌速递") } label: {
                    Image(systemName: "play.fill").foregroundColor(T.accent)
                }
                .disabled(songs.isEmpty)
            }
        }
        .onAppear { if songs.isEmpty { load() } }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.newSongs(page: page, size: 30) { list in
            loading = false
            if list.isEmpty { end = true }
            var seen = Set(songs.map { $0.hash })
            for s in list where !seen.contains(s.hash) {
                songs.append(s)
                seen.insert(s.hash)
            }
        }
    }
}

// MARK: - 歌手列表

struct SingerListView: View {
    @State private var artists: [Artist] = []
    @State private var page = 1
    @State private var loading = false
    @State private var end = false

    private let cols = [GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12),
                        GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: cols, spacing: 16) {
                ForEach(artists) { a in
                    NavigationLink(destination: ArtistView(artist: a)) {
                        VStack(spacing: 7) {
                            KCover(url: a.avatar, size: 88, radius: 44)
                            Text(a.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(T.text)
                                .lineLimit(1)
                            if !a.fans.isEmpty {
                                Text(a.fans + " 粉丝")
                                    .font(.system(size: 10))
                                    .foregroundColor(T.sub)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if artists.isEmpty {
                Hint(text: loading ? "加载中…" : "没拉到歌手")
            } else if !end {
                Button { page += 1; load() } label: {
                    Text(loading ? "加载中…" : "加载更多")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(T.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
            }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("歌手")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if artists.isEmpty { load() } }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.singers(page: page, size: 30) { list in
            loading = false
            if list.isEmpty { end = true }
            var seen = Set(artists.map { $0.id })
            for a in list where !seen.contains(a.id) {
                artists.append(a)
                seen.insert(a.id)
            }
        }
    }
}

// MARK: - 歌单广场（原「分类」页已合并进来：顶部固定 tab + 最右分层菜单）

/// 顶部可固定的分类 tab
struct PlazaTab: Codable, Identifiable, Hashable {
    var id: String
    var name: String
}

struct AllPlaylistsView: View {
    @State private var tiles: [Tile] = []
    @State private var groups: [TagGroup] = []
    @State private var cat = "0"
    @State private var loading = false
    @State private var loadedOnce = false
    @State private var showMenu = false
    @State private var pins: [PlazaTab] = []
    @AppStorage("plazaPins") private var pinsRaw = ""

    private let defPins = [PlazaTab(id: "0", name: "推荐"),
                           PlazaTab(id: "11292", name: "Hi-Res"),
                           PlazaTab(id: "587", name: "学习"),
                           PlazaTab(id: "670", name: "下午茶"),
                           PlazaTab(id: "583", name: "睡前"),
                           PlazaTab(id: "69", name: "运动")]

    private let cols = [GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                tabBar
                LazyVGrid(columns: cols, spacing: 16) {
                    ForEach(tiles) { t in
                        NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                            PlazaCard(tile: t)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)

                if tiles.isEmpty {
                    Hint(text: loading ? "加载中…" : "没拉到歌单")
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 100)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("歌单广场")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showMenu) {
            PlazaMenuSheet(groups: groups, pins: $pins, current: cat,
                           onPick: pick, onChange: savePins)
        }
        .onAppear {
            guard !loadedOnce else { return }
            loadedOnce = true
            loadPins()
            Api.shared.playlistTags { g in groups = g }
            load()
        }
    }

    // MARK: 顶部 tab 行（选中/固定的分类在这里，最右是分层菜单）

    private var tabBar: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(pins) { t in
                        Button { pick(t) } label: {
                            Text(t.name)
                                .font(.system(size: 16, weight: cat == t.id ? .semibold : .regular))
                                .foregroundColor(cat == t.id ? T.text : T.sub)
                                .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            Divider().frame(height: 18)

            Button { showMenu = true } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(T.text)
                    .frame(width: 46, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func pick(_ t: PlazaTab) {
        if !pins.contains(where: { $0.id == t.id }) {
            pins.append(t)
            savePins()
        }
        guard cat != t.id else { return }
        cat = t.id
        tiles = []
        load()
    }

    // MARK: 固定 tab 的持久化

    private func loadPins() {
        if let d = pinsRaw.data(using: .utf8),
           let v = try? JSONDecoder().decode([PlazaTab].self, from: d),
           !v.isEmpty {
            pins = v
        } else {
            pins = defPins
        }
        if !pins.contains(where: { $0.id == "0" }) {
            pins.insert(PlazaTab(id: "0", name: "推荐"), at: 0)
        }
    }

    private func savePins() {
        if let d = try? JSONEncoder().encode(pins) {
            pinsRaw = String(data: d, encoding: .utf8) ?? ""
        }
    }

    // MARK: 数据（和飞牛一样走 top_playlist）

    private func load() {
        guard !loading else { return }
        loading = true
        let c = cat
        Api.shared.playlists(categoryId: c, page: 1, size: 12) { list in
            loading = false
            guard c == cat else { return }
            tiles = list
        }
    }
}

// MARK: - 分层菜单（点击切换分类，星标决定是否固定在顶部）

struct PlazaMenuSheet: View {
    var groups: [TagGroup]
    @Binding var pins: [PlazaTab]
    var current: String
    var onPick: (PlazaTab) -> Void
    var onChange: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section {
                    row(PlazaTab(id: "0", name: "推荐"), locked: true)
                } header: {
                    Text("默认")
                }

                ForEach(groups) { g in
                    Section {
                        ForEach(g.children) { t in
                            row(PlazaTab(id: t.id, name: t.name), locked: false)
                        }
                    } header: {
                        Text(g.name)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("分层菜单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func row(_ tab: PlazaTab, locked: Bool) -> some View {
        let pinned = pins.contains(where: { $0.id == tab.id })
        return HStack(spacing: 10) {
            Button {
                onPick(tab)
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Text(tab.name)
                        .font(.system(size: 15))
                        .foregroundColor(current == tab.id ? T.accent : T.text)
                    if current == tab.id {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(T.accent)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                toggle(tab, locked: locked)
            } label: {
                Image(systemName: pinned ? "star.fill" : "star")
                    .font(.system(size: 15))
                    .foregroundColor(pinned ? T.accent : T.dim)
                    .frame(width: 34, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
        }
    }

    private func toggle(_ tab: PlazaTab, locked: Bool) {
        guard !locked else { return }
        if let i = pins.firstIndex(where: { $0.id == tab.id }) {
            pins.remove(at: i)
        } else {
            pins.append(tab)
        }
        onChange()
    }
}

// MARK: - 分类（大分类 → 小分类）

struct TagView: View {
    @State private var groups: [TagGroup] = []
    @State private var sel = 0
    @State private var loading = true

    private let cols = [GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if groups.isEmpty {
                    Hint(text: loading ? "加载中…" : "没拉到分类")
                } else {
                    // 一级：大分类
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                                Button { sel = i } label: {
                                    Text(g.name)
                                        .font(.system(size: 13, weight: sel == i ? .semibold : .regular))
                                        .foregroundColor(sel == i ? .white : T.dim)
                                        .padding(.horizontal, 15)
                                        .padding(.vertical, 7)
                                        .background(sel == i ? T.accent : T.fill, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // 二级：该大分类下的小分类
                    let kids = groups[sel].children
                    HStack(alignment: .firstTextBaseline) {
                        Text(groups[sel].name)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(T.text)
                        Text("\(kids.count) 个分类")
                            .font(.system(size: 11))
                            .foregroundColor(T.sub)
                    }
                    .padding(.horizontal, 16)

                    LazyVGrid(columns: cols, spacing: 10) {
                        ForEach(kids) { t in
                            NavigationLink(destination: TagPlaylistsView(tag: t)) {
                                Text(t.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(T.text)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .kCard(12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)

                    if kids.isEmpty { Hint(text: "这个分类下面还没有小分类") }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 96)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("分类")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if groups.isEmpty {
                Api.shared.playlistTags { list in
                    loading = false
                    groups = list
                }
            }
        }
    }
}

struct TagPlaylistsView: View {
    let tag: TagName
    @State private var tiles: [Tile] = []
    @State private var page = 1
    @State private var loading = false
    @State private var end = false

    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: cols, spacing: 18) {
                ForEach(tiles) { t in
                    NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                        TileCard(tile: t)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if tiles.isEmpty {
                Hint(text: loading ? "加载中…" : "这个分类没拉到歌单")
            } else if !end {
                Button { page += 1; load() } label: {
                    Text(loading ? "加载中…" : "加载更多")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(T.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
            }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(tag.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if tiles.isEmpty { load() } }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.playlistsByTag(tag.id, page: page, size: 16) { list in
            loading = false
            if list.isEmpty { end = true }
            var seen = Set(tiles.map { $0.id })
            for t in list where !seen.contains(t.id) {
                tiles.append(t)
                seen.insert(t.id)
            }
        }
    }
}
