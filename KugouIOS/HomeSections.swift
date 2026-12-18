import SwiftUI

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
                        Divider().background(T.line).padding(.leading, 76)
                    }
                }
            }
            .padding(.horizontal, 16)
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
                    Button { player.play(store.recent, at: 0) } label: {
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
                    Divider().background(T.line).padding(.leading, 76)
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
            .padding(.horizontal, 16)
            if songs.isEmpty { Hint(text: loading ? "加载中…" : "没拉到新歌") }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("新歌速递")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { player.play(songs, at: 0) } label: {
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
                Hint(text: loading ? "加载中…" : "没拉到歌单")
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
        .navigationTitle("歌单")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if tiles.isEmpty { load() } }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.playlists(page: page) { list in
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

// MARK: - 分类（标签 → 该分类歌单）

struct TagView: View {
    @State private var tags: [TagName] = []
    @State private var loading = true

    private let cols = [GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: cols, spacing: 10) {
                ForEach(tags) { t in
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
            .padding(.top, 8)
            if tags.isEmpty {
                Hint(text: loading ? "加载中…" : "没拉到分类")
            }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("分类")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if tags.isEmpty {
                Api.shared.playlistTags { list in
                    loading = false
                    tags = list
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
