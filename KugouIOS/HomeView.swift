import SwiftUI

struct HomeView: View {
    @EnvironmentObject var player: Player
    @State private var tiles: [Tile] = []
    @State private var daily: [Song] = []
    @State private var page = 1
    @State private var loading = false
    @State private var end = false

    private let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    if !daily.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("每日推荐").font(.system(size: 16, weight: .bold)).foregroundColor(T.text)
                                Spacer()
                                Button { player.play(daily, at: 0) } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "play.fill").font(.system(size: 10))
                                        Text("播放全部").font(.system(size: 12))
                                    }
                                    .foregroundColor(T.accent)
                                }
                                .buttonStyle(.plain)
                            }
                            ForEach(Array(daily.prefix(5).enumerated()), id: \.element.id) { i, s in
                                SongRow(song: s, index: i, songs: daily)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                    }

                    HStack(alignment: .firstTextBaseline) {
                        Text("推荐歌单").font(.system(size: 18, weight: .bold)).foregroundColor(T.text)
                        Spacer()
                        Text("来自酷狗精选").font(.system(size: 11)).foregroundColor(T.sub)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)

                    LazyVGrid(columns: cols, spacing: 18) {
                        ForEach(tiles) { t in
                            NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                                TileCard(tile: t)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)

                    if tiles.isEmpty {
                        Hint(text: loading ? "加载中…" : "没拉到歌单，下拉重试")
                    } else if !end {
                        Button {
                            page += 1
                            load()
                        } label: {
                            Text(loading ? "加载中…" : "加载更多")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(T.accent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                    }
                }
                .padding(.bottom, 90)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("推荐").font(.system(size: 15, weight: .semibold)).foregroundColor(T.text)
                }
            }
            .onAppear {
                if tiles.isEmpty { load() }
                if daily.isEmpty { Api.shared.everyday { daily = $0 } }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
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
