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

// MARK: - 全部歌单（分类浏览）

struct AllPlaylistsView: View {
    @State private var tiles: [Tile] = []
    @State private var cats: [TagName] = []
    @State private var cat = "0"
    @State private var loading = false
    @State private var loadedOnce = false

    private let cols = [GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                chips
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
        .onAppear {
            guard !loadedOnce else { return }
            loadedOnce = true
            loadCats()
            load()
        }
    }

    // MARK: 分类切换

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                chipItem("0", "推荐")
                ForEach(cats) { c in
                    chipItem(c.id, c.name)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func chipItem(_ id: String, _ name: String) -> some View {
        Button {
            guard cat != id else { return }
            cat = id
            tiles = []
            load()
        } label: {
            Text(name)
                .font(.system(size: 16, weight: cat == id ? .semibold : .regular))
                .foregroundColor(cat == id ? T.text : T.sub)
                .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }

    // MARK: 数据（和飞牛一样走 top_playlist，只取 12 条）

    private func loadCats() {
        Api.shared.playlistTags { groups in
            // 和酷狗歌单广场一致：Hi-Res 打头，再跟「场景」下面的学习 / 下午茶 / 睡前 / 运动……
            var out: [TagName] = [TagName(id: "11292", name: "Hi-Res")]
            if let scene = groups.first(where: { $0.name.contains("场景") }) ?? groups.first {
                out.append(contentsOf: scene.children)
            }
            cats = out
        }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.playlists(categoryId: cat, page: 1, size: 12) { list in
            loading = false
            tiles = list
        }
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
