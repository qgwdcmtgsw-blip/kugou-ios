import SwiftUI

struct SearchView: View {
    @State private var kw = ""
    @State private var mode = 0 // 0 歌曲 1 歌单
    @State private var songs: [Song] = []
    @State private var lists: [Tile] = []
    @State private var hot: [String] = []
    @State private var loading = false
    @State private var searched = false
    @FocusState private var focused: Bool

    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    searchBar
                    chips
                    if !searched {
                        hotBlock
                    } else if loading {
                        Hint(text: "搜索中…")
                    } else if mode == 0 {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                                SongRow(song: s, index: i, songs: songs)
                                Divider().background(T.line).padding(.leading, 76)
                            }
                        }
                        .padding(.horizontal, 16)
                        if songs.isEmpty { Hint(text: "没搜到歌曲") }
                    } else {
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
                    }
                }
                .padding(.bottom, 90)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("搜索").font(.system(size: 15, weight: .semibold)).foregroundColor(T.text)
                }
            }
            .onAppear {
                if hot.isEmpty {
                    Api.shared.hotWords { hot = $0 }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundColor(T.sub)
                TextField("搜歌曲、歌单", text: $kw)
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
        HStack(spacing: 8) {
            ForEach(Array(["歌曲", "歌单"].enumerated()), id: \.offset) { i, name in
                Button {
                    mode = i
                    if searched && !kw.isEmpty { doSearch(kw) }
                } label: {
                    Text(name)
                        .font(.system(size: 13, weight: mode == i ? .semibold : .regular))
                        .foregroundColor(mode == i ? .white : T.dim)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(mode == i ? T.accent : T.fill,
                                    in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
    }

    private var hotBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("热搜榜").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(hot, id: \.self) { w in
                    Button { kw = w; doSearch(w) } label: {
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
            if hot.isEmpty { Hint(text: "热搜没拉到") }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private func doSearch(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        focused = false
        searched = true
        loading = true
        if mode == 0 {
            Api.shared.searchSongs(q) { list in
                loading = false
                songs = list
            }
        } else {
            Api.shared.searchPlaylists(q) { list in
                loading = false
                lists = list
            }
        }
    }
}
