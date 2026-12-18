import SwiftUI

struct SearchView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var player: Player

    /// 点「排行榜」这类 Tab 页入口时切 Tab
    var onTab: (Int) -> Void = { _ in }

    @State private var kw = ""
    @State private var mode = 0 // 0 综合 1 歌曲 2 歌单 3 歌手 4 专辑 5 MV
    @State private var songs: [Song] = []
    @State private var lists: [Tile] = []
    @State private var artists: [Artist] = []
    @State private var albums: [Album] = []
    @State private var mvs: [MvItem] = []
    @State private var hot: [String] = []
    @State private var pending = 0
    @State private var searched = false
    @FocusState private var focused: Bool

    private let tabs = ["综合", "歌曲", "歌单", "歌手", "专辑", "MV"]
    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    private var loading: Bool { pending > 0 }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    searchBar
                    if searched { chips }
                    content
                }
                .padding(.bottom, 96)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("搜索").font(.system(size: 15, weight: .semibold)).foregroundColor(T.text)
                }
            }
            .onAppear {
                if hot.isEmpty { Api.shared.hotWords { hot = $0 } }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    // MARK: 搜索框 / 分类

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundColor(T.sub)
                TextField("搜索歌曲、歌手、歌单、专辑、MV", text: $kw)
                    .font(.system(size: 14))
                    .foregroundColor(T.text)
                    .focused($focused)
                    .submitLabel(.search)
                    .onSubmit { doSearch(kw) }
                if !kw.isEmpty {
                    Button { kw = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(T.sub)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(T.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button { doSearch(kw) } label: {
                Text("搜索").font(.system(size: 14, weight: .semibold)).foregroundColor(T.accent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tabs.indices, id: \.self) { i in
                    Button {
                        guard mode != i else { return }
                        mode = i
                        if !kw.isEmpty { fetchForMode() }
                    } label: {
                        Text(tabs[i])
                            .font(.system(size: 13, weight: mode == i ? .semibold : .regular))
                            .foregroundColor(mode == i ? .white : T.dim)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7)
                            .background(mode == i ? T.accent : T.fill, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: 内容区

    @ViewBuilder
    private var content: some View {
        if !searched {
            entryGrid
            historyBlock
            hotBlock
        } else if loading && songs.isEmpty && lists.isEmpty && artists.isEmpty {
            Hint(text: "搜索中…")
        } else {
            switch mode {
            case 0:
                complexBlock
            case 1:
                songList(songs, empty: "没搜到歌曲")
            case 2:
                LazyVGrid(columns: cols, spacing: 18) {
                    ForEach(lists) { t in
                        NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                            TileCard(tile: t)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                if lists.isEmpty { Hint(text: "没搜到歌单") }
            case 3:
                LazyVStack(spacing: 0) {
                    ForEach(artists) { a in
                        NavigationLink(destination: ArtistView(artist: a)) {
                            artistRow(a)
                        }
                        .buttonStyle(.plain)
                        Divider().background(T.line).padding(.leading, 74)
                    }
                }
                .padding(.horizontal, 16)
                if artists.isEmpty { Hint(text: "没搜到歌手") }
            case 4:
                LazyVGrid(columns: cols, spacing: 18) {
                    ForEach(albums) { a in
                        NavigationLink(destination: AlbumView(album: a)) {
                            AlbumCard(album: a)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                if albums.isEmpty { Hint(text: "没搜到专辑") }
            default:
                LazyVGrid(columns: cols, spacing: 18) {
                    ForEach(mvs) { m in
                        NavigationLink(destination: MvView(mv: m)) {
                            MvCard(mv: m)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                if mvs.isEmpty { Hint(text: "没搜到 MV") }
            }
        }
    }

    // MARK: 综合结果（歌手 + 歌单 + 歌曲 三块）

    private var complexBlock: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !artists.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("歌手").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                        Spacer()
                        Button { mode = 3 } label: {
                            Text("查看全部").font(.system(size: 11)).foregroundColor(T.dim)
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(artists.prefix(2)) { a in
                        NavigationLink(destination: ArtistView(artist: a)) {
                            artistRow(a)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            if !lists.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("歌单").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                        Spacer()
                        Button { mode = 2 } label: {
                            Text("查看全部").font(.system(size: 11)).foregroundColor(T.dim)
                        }
                        .buttonStyle(.plain)
                    }
                    LazyVGrid(columns: cols, spacing: 18) {
                        ForEach(lists.prefix(2)) { t in
                            NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                                TileCard(tile: t)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("歌曲").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                    Spacer()
                    if !songs.isEmpty {
                        Button { mode = 1 } label: {
                            Text("查看全部").font(.system(size: 11)).foregroundColor(T.dim)
                        }
                        .buttonStyle(.plain)
                        Button { player.play(songs, at: 0, from: "搜索结果") } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "play.fill").font(.system(size: 9))
                                Text("播放全部").font(.system(size: 11))
                            }
                            .foregroundColor(T.accent)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                songList(Array(songs.prefix(6)), empty: "换个关键词试试")
            }
        }
    }

    @ViewBuilder
    private func songList(_ list: [Song], empty: String) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                SongRow(song: s, index: i, songs: list)
                    .padding(.leading, 22)
                    .padding(.trailing, 16)
            }
        }
        if list.isEmpty { Hint(text: empty) }
    }

    private func artistRow(_ a: Artist) -> some View {
        HStack(spacing: 12) {
            KCover(url: a.avatar, size: 46, radius: 23)
            VStack(alignment: .leading, spacing: 3) {
                Text(a.name).font(.system(size: 14, weight: .medium)).foregroundColor(T.text).lineLimit(1)
                Text([a.songs, a.fans.isEmpty ? "" : a.fans + "粉丝"].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 11)).foregroundColor(T.dim).lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 11)).foregroundColor(T.sub)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    // MARK: 空态：入口宫格（对齐飞牛的搜索宫格）

    private var entryGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)],
                  spacing: 10) {
            NavigationLink(destination: SingerListView()) {
                GridEntry(icon: "person.2.fill", title: "歌手")
            }
            .buttonStyle(.plain)

            Button { onTab(1) } label: {
                GridEntry(icon: "chart.bar.fill", title: "排行榜")
            }
            .buttonStyle(.plain)

            NavigationLink(destination: TagView()) {
                GridEntry(icon: "square.grid.2x2", title: "分类")
            }
            .buttonStyle(.plain)

            NavigationLink(destination: AllPlaylistsView()) {
                GridEntry(icon: "music.note.list", title: "歌单")
            }
            .buttonStyle(.plain)

            NavigationLink(destination: NewSongsView()) {
                GridEntry(icon: "sparkles", title: "新歌")
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 2)
    }

    private var historyBlock: some View {
        Group {
            if !store.searchHistory.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("历史搜索").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
                        Spacer()
                        Button { store.clearHistory() } label: {
                            Text("清空").font(.system(size: 11)).foregroundColor(T.sub)
                        }
                        .buttonStyle(.plain)
                    }
                    FlowChips(items: store.searchHistory) { w in
                        kw = w
                        doSearch(w)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            }
        }
    }

    private var hotBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("热门搜索").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
                Spacer()
                if !hot.isEmpty {
                    Text("\(hot.count) 条").font(.system(size: 11)).foregroundColor(T.sub)
                }
            }
            FlowChips(items: hot) { w in
                kw = w
                doSearch(w)
            }
            if hot.isEmpty { Hint(text: "热搜没拉到") }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    // MARK: 搜索

    private func doSearch(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        focused = false
        searched = true
        mode = 0
        songs = []
        lists = []
        artists = []
        albums = []
        mvs = []
        store.pushHistory(q)
        pending = 3
        Api.shared.searchSongs(q) { list in
            songs = list
            done()
        }
        Api.shared.searchPlaylists(q) { list in
            lists = list
            done()
        }
        Api.shared.searchAuthors(q) { list in
            artists = list
            done()
        }
    }

    /// 切 Tab 时按需补拉该类型
    private func fetchForMode() {
        let q = kw.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        switch mode {
        case 4 where albums.isEmpty:
            pending += 1
            Api.shared.searchAlbums(q) { list in
                albums = list
                done()
            }
        case 5 where mvs.isEmpty:
            pending += 1
            Api.shared.searchMvs(q) { list in
                mvs = list
                done()
            }
        default:
            break
        }
    }

    private func done() {
        pending = max(pending - 1, 0)
    }
}

/// 自适应换行的小胶囊（搜索历史 / 热搜）
struct FlowChips: View {
    let items: [String]
    var onTap: (String) -> Void

    private let cols = [GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: cols, spacing: 8) {
            ForEach(items, id: \.self) { w in
                Button { onTap(w) } label: {
                    Text(w)
                        .font(.system(size: 12))
                        .foregroundColor(T.dim)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(T.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
