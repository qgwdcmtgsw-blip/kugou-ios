import SwiftUI

struct RankView: View {
    @State private var tiles: [Tile] = []
    @State private var loading = false

    var body: some View {
        NavigationView {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(tiles) { t in
                        NavigationLink(destination: RankDetailView(rankid: t.id, cid: t.extra, title: t.name)) {
                            HStack(spacing: 12) {
                                KCover(url: t.cover, size: 64, radius: 10)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(t.name).font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(T.text).lineLimit(1)
                                    Text(t.sub).font(.system(size: 11)).foregroundColor(T.dim)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold)).foregroundColor(T.sub)
                            }
                            .padding(10)
                            .kCard(14)
                        }
                        .buttonStyle(.plain)
                    }
                    if tiles.isEmpty { Hint(text: loading ? "加载中…" : "榜单没拉到") }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 90)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("排行").font(.system(size: 15, weight: .semibold)).foregroundColor(T.text)
                }
            }
            .onAppear {
                if tiles.isEmpty && !loading {
                    loading = true
                    Api.shared.ranks { list in
                        loading = false
                        tiles = list
                    }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}

struct RankDetailView: View {
    let rankid: String
    let cid: String
    let title: String

    @State private var songs: [Song] = []
    @State private var loading = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                    SongRow(song: s, index: i, songs: songs)
                    Divider().background(T.line).padding(.leading, 76)
                }
                if songs.isEmpty { Hint(text: loading ? "加载中…" : "这个榜单暂时没有数据") }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 90)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard songs.isEmpty, !loading else { return }
            loading = true
            Api.shared.rankSongs(rankid: rankid, cid: cid) { list in
                loading = false
                songs = list
            }
        }
    }
}
