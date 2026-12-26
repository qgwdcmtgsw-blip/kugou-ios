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
    @State private var suggests: [String] = []
    @FocusState private var focused: Bool

    // MARK: - 分页状态（各类型独立页码 / 是否还有更多 / 是否正在加载下一页）
    @State private var songPage = 1
    @State private var listPage = 1
    @State private var artistPage = 1
    @State private var albumPage = 1
    @State private var mvPage = 1
    @State private var songMore = true
    @State private var listMore = true
    @State private var artistMore = true
    @State private var albumMore = true
    @State private var mvMore = true
    @State private var loadingMore = false

    private let tabs = ["综合", "歌曲", "歌单", "歌手", "专辑", "MV"]
    private let cols3 = [GridItem(.flexible(), spacing: 12),
                         GridItem(.flexible(), spacing: 12),
                         GridItem(.flexible(), spacing: 12)]

    private var loading: Bool { pending > 0 }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    // 大标题 + 搜索框合成一个头部，比原来「标题、搜索框各自一行」更紧
                    VStack(alignment: .leading, spacing: 10) {
                        Text("搜索")
                            .font(.system(size: 30, weight: .heavy))
                            .foregroundColor(T.text)
                        searchBar
                    }
                    .padding(.horizontal, 16)
                    if searched { chips }
                    content
                }
                .padding(.top, 2)
                .padding(.bottom, 156)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarHidden(true)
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
                    .onChange(of: kw) { v in
                        if v.isEmpty { suggests = [] ; return }
                        Api.shared.suggest(v) { suggests = $0 }
                    }
                if !kw.isEmpty {
                    Button { resetAll() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(T.sub)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(T.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button { doSearch(kw) } label: {
                Text("搜索")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 42)
                    .background(T.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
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

    /// 输入联想：边打边出候选词，点一下直接搜（对接 /search/suggest）
    private var suggestBlock: some View {
        VStack(spacing: 0) {
            ForEach(Array(suggests.enumerated()), id: \.offset) { _, s in
                Button {
                    kw = s
                    suggests = []
                    doSearch(s)
                    focused = false
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundColor(T.sub)
                        Text(s)
                            .font(.system(size: 14))
                            .foregroundColor(T.text)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.left")
                            .font(.system(size: 11))
                            .foregroundColor(T.sub.opacity(0.55))
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if s != suggests.last {
                    Divider().background(T.line).padding(.leading, 38)
                }
            }
        }
        .kCard(14)
        .padding(.horizontal, 16)
    }

    // MARK: 内容区

    @ViewBuilder
    private var content: some View {
        if !searched {
            if !suggests.isEmpty { suggestBlock }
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
                LazyVGrid(columns: cols3, spacing: 18) {
                    ForEach(lists) { t in
                        NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                            TileCard(tile: t)
                        }
                        .buttonStyle(.plain)
                        .onAppear { if t.id == lists.last?.id { loadMore() } }
                    }
                }
                .padding(.horizontal, 16)
                footerHint(listCount: lists.count, more: listMore)
            case 3:
                LazyVStack(spacing: 0) {
                    ForEach(artists) { a in
                        NavigationLink(destination: ArtistView(artist: a)) {
                            artistRow(a)
                        }
                        .buttonStyle(.plain)
                        Divider().background(T.line).padding(.leading, 74)
                        .onAppear { if a.id == artists.last?.id { loadMore() } }
                    }
                }
                .padding(.horizontal, 16)
                footerHint(listCount: artists.count, more: artistMore)
            case 4:
                LazyVGrid(columns: cols3, spacing: 18) {
                    ForEach(albums) { a in
                        NavigationLink(destination: AlbumView(album: a)) {
                            AlbumCard(album: a)
                        }
                        .buttonStyle(.plain)
                        .onAppear { if a.id == albums.last?.id { loadMore() } }
                    }
                }
                .padding(.horizontal, 16)
                footerHint(listCount: albums.count, more: albumMore)
            default:
                LazyVGrid(columns: cols3, spacing: 18) {
                    ForEach(mvs) { m in
                        NavigationLink(destination: MvView(mv: m)) {
                            MvCard(mv: m)
                        }
                        .buttonStyle(.plain)
                        .onAppear { if m.id == mvs.last?.id { loadMore() } }
                    }
                }
                .padding(.horizontal, 16)
                footerHint(listCount: mvs.count, more: mvMore)
            }
        }
    }

    @ViewBuilder
    private func footerHint(listCount: Int, more: Bool) -> some View {
        if listCount == 0 {
            Hint(text: "没搜到相关内容")
        } else if loadingMore {
            Hint(text: "加载中…")
        } else if !more {
            Text("已经到底啦").font(.system(size: 11)).foregroundColor(T.sub)
                .frame(maxWidth: .infinity).padding(.top, 8)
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
                    LazyVGrid(columns: cols3, spacing: 18) {
                        ForEach(lists.prefix(3)) { t in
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
                SongRow(song: s, index: i, songs: list, large: true)
                    .padding(.leading, 16)
                    .padding(.trailing, 16)
                    .onAppear { if s.id == list.last?.id { loadMore() } }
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
        // 4 个入口排一行，避免 3+1 孤行
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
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

            NavigationLink(destination: AllPlaylistsView()) {
                GridEntry(icon: "music.note.list", title: "歌单广场")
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

    // MARK: 搜索 / 分页

    private func resetAll() {
        kw = ""
        searched = false
        mode = 0
        songs = []
        lists = []
        artists = []
        albums = []
        mvs = []
        songPage = 1; listPage = 1; artistPage = 1; albumPage = 1; mvPage = 1
        songMore = true; listMore = true; artistMore = true; albumMore = true; mvMore = true
        loadingMore = false
        focused = false
    }

    private func doSearch(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        focused = false
        searched = true
        mode = 0
        songs = []; lists = []; artists = []; albums = []; mvs = []
        songPage = 1; listPage = 1; artistPage = 1; albumPage = 1; mvPage = 1
        songMore = true; listMore = true; artistMore = true; albumMore = true; mvMore = true
        loadingMore = false
        store.pushHistory(q)
        pending = 3
        Api.shared.searchSongs(q) { list in songs = list; done() }
        Api.shared.searchPlaylists(q) { list in lists = list; done() }
        Api.shared.searchAuthors(q) { list in artists = list; done() }
    }

    /// 切 Tab 时按需补拉该类型（空才拉第一页）
    private func fetchForMode() {
        let q = kw.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        switch mode {
        case 4 where albums.isEmpty:
            pending += 1
            Api.shared.searchAlbums(q) { list in albums = list; done() }
        case 5 where mvs.isEmpty:
            pending += 1
            Api.shared.searchMvs(q) { list in mvs = list; done() }
        case 3 where artists.isEmpty:
            pending += 1
            Api.shared.searchAuthors(q) { list in artists = list; done() }
        default:
            break
        }
    }

    /// 滚动到底：按当前 Tab 追加下一页
    private func loadMore() {
        let q = kw.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, !loadingMore else { return }
        switch mode {
        case 1:
            guard songMore else { return }
            loadingMore = true
            songPage += 1
            Api.shared.searchSongs(q, page: songPage) { list in
                songs += list.filter { !songs.contains($0) }
                songMore = !list.isEmpty
                loadingMore = false
            }
        case 2:
            guard listMore else { return }
            loadingMore = true
            listPage += 1
            Api.shared.searchPlaylists(q, page: listPage) { list in
                lists += list.filter { !lists.map(\.id).contains($0.id) }
                listMore = !list.isEmpty
                loadingMore = false
            }
        case 3:
            guard artistMore else { return }
            loadingMore = true
            artistPage += 1
            Api.shared.searchAuthors(q, page: artistPage) { list in
                artists += list.filter { !artists.map(\.id).contains($0.id) }
                artistMore = !list.isEmpty
                loadingMore = false
            }
        case 4:
            guard albumMore else { return }
            loadingMore = true
            albumPage += 1
            Api.shared.searchAlbums(q, page: albumPage) { list in
                albums += list.filter { !albums.map(\.id).contains($0.id) }
                albumMore = !list.isEmpty
                loadingMore = false
            }
        case 5:
            guard mvMore else { return }
            loadingMore = true
            mvPage += 1
            Api.shared.searchMvs(q, page: mvPage) { list in
                mvs += list.filter { !mvs.map(\.id).contains($0.id) }
                mvMore = !list.isEmpty
                loadingMore = false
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

    var body: some View {
        // 宽度跟着文字走，一行放不下自动换行，整体左对齐
        WrapLayout(spacing: 8, lineSpacing: 8) {
            ForEach(items, id: \.self) { w in
                Button { onTap(w) } label: {
                    Text(w)
                        .font(.system(size: 12))
                        .foregroundColor(T.dim)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(T.card, in: RoundedRectangle(cornerRadius: T.r.chip, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: T.r.chip, style: .continuous)
                                .strokeBorder(T.line, lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
