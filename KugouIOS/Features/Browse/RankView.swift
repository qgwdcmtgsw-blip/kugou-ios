import SwiftUI

struct RankView: View {
    @State private var tiles: [Tile] = []
    @State private var loading = false
    @State private var sel = 1

    /// 后端的 classify 1..5，对应下面这五组
    private let groups: [(id: Int, name: String)] = [
        (1, "官方榜"), (2, "地区榜"), (3, "特色榜"), (4, "国际榜"), (5, "曲风榜")
    ]

    /// 两列：榜单封面比三列大一倍，榜单名和更新时间看得清
    private let cols = [GridItem(.flexible(), spacing: 14),
                        GridItem(.flexible(), spacing: 14)]

    private var shown: [Tile] {
        tiles.filter { $0.group == "\(sel)" }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PageHeader(title: "排行")
                        .padding(.top, 2)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(0..<groups.count, id: \.self) { i in
                                Button {
                                    sel = groups[i].id
                                } label: {
                                    Text("\(groups[i].name) \(tiles.filter { $0.group == "\(groups[i].id)" }.count)")
                                        .font(.system(size: 13, weight: sel == groups[i].id ? .semibold : .regular))
                                        .foregroundColor(sel == groups[i].id ? .white : T.dim)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 7)
                                        .background(sel == groups[i].id ? T.accent : T.fill, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                    }

                    LazyVGrid(columns: cols, spacing: 18) {
                        ForEach(shown) { t in
                            NavigationLink(destination: RankDetailView(rankid: t.id, cid: t.extra, title: t.name)) {
                                PlazaCard(tile: t, showPlayCount: false, showSub: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)

                    if shown.isEmpty { Hint(text: loading ? "加载中…" : "榜单没拉到") }
                }
                .padding(.top, 6)
                .padding(.bottom, 156)
            }
            .background(T.bg.ignoresSafeArea())
            .navigationBarHidden(true)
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

    @EnvironmentObject var player: Player
    @State private var songs: [Song] = []
    @State private var loading = false
    @StateObject private var sel = SelectModel()

    private var pickedSongs: [Song] { songs.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                hero
                ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                    SongRow(
                        song: s,
                        index: i,
                        songs: songs,
                        large: true,
                        selecting: sel.selecting,
                        selected: sel.picked.contains(s.hash),
                        onToggleSelect: { sel.toggle(s.hash) }
                    )
                    .padding(.leading, 16)
                    .padding(.trailing, 16)
                }
                if songs.isEmpty { Hint(text: loading ? "加载中…" : "这个榜单暂时没有数据") }
            }
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                SelectToolbar(sel: sel, allSongs: songs) {
                    player.play(songs, at: 0, from: title)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if sel.selecting {
                SelectActionBar(pickedSongs: pickedSongs) { sel.close() }
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(.easeOut(duration: 0.22), value: sel.selecting)
        .onChange(of: sel.selecting) { v in Player.shared.miniBarHidden = v }
        .onDisappear { Player.shared.miniBarHidden = false }
        .onAppear {
            guard songs.isEmpty, !loading else { return }
            loading = true
            Api.shared.rankSongs(rankid: rankid, cid: cid) { list in
                loading = false
                songs = list
            }
        }
    }

    private var hero: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.brandGradient)
                    Image(systemName: "chart.bar.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(width: 74, height: 74)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 20, weight: .heavy))
                        .foregroundColor(T.text)
                        .lineLimit(2)
                    Text(songs.isEmpty ? "实时榜单" : "\(songs.count) 首 · 实时更新")
                        .font(.system(size: 12))
                        .foregroundColor(T.dim)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(T.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(T.line, lineWidth: 1))
            Button {
                guard !songs.isEmpty else { return }
                player.play(songs, at: 0, from: title)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                    Text("播放全部").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(T.brandGradient, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(songs.isEmpty)
            .opacity(songs.isEmpty ? 0.45 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }
}
