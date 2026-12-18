import SwiftUI

struct SearchView: View {
    @EnvironmentObject var store: Store

    @State private var kw = ""
    @State private var mode = 0 // 0 歌曲 1 歌单 2 歌手 3 专辑 4 MV
    @State private var songs: [Song] = []
    @State private var lists: [Tile] = []
    @State private var artists: [Artist] = []
    @State private var albums: [Album] = []
    @State private var mvs: [MvItem] = []
    @State private var hot: [String] = []
    @State private var loading = false
    @State private var searched = false
    @FocusState private var focused: Bool

    private let tabs = ["歌曲", "歌单", "歌手", "专辑", "MV"]
    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    searchBar
                    chips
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
                TextField("搜歌曲、歌单、歌手", text: $kw)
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
                ForEach(Array(tabs.enumerated()), id: \.offset) { i, name in
                    Button {
                        guard mode != i else { return }
                        mode = i
                        if searched && !kw.isEmpty { doSearch(kw) }
                    } label: {
                        Text(name)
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
            historyBlock
            hotBlock
        } else if loading {
            Hint(text: "搜索中…")
        } else {
            switch mode {
            case 0:
                LazyVStack(spacing: 0) {
                    ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                        SongRow(song: s, index: i, songs: songs)
                        Divider().background(T.line).padding(.leading, 76)
                    }
                }
                .padding(.horizontal, 16)
                if songs.isEmpty { Hint(text: "没搜到歌曲") }
            case 1:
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
            case 2:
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
            case 3:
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

    private var historyBlock: some View {
        Group {
            if !store.searchHistory.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("搜索历史").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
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
            Text("热搜榜").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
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
        loading = true
        store.pushHistory(q)
        switch mode {
        case 0:
            Api.shared.searchSongs(q) { list in
                loading = false
                songs = list
            }
        case 1:
            Api.shared.searchPlaylists(q) { list in
                loading = false
                lists = list
            }
        case 2:
            Api.shared.searchAuthors(q) { list in
                loading = false
                artists = list
            }
        case 3:
            Api.shared.searchAlbums(q) { list in
                loading = false
                albums = list
            }
        default:
            Api.shared.searchMvs(q) { list in
                loading = false
                mvs = list
            }
        }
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
