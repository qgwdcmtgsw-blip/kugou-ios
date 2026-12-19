import SwiftUI

/// 歌单 / 榜单 / 歌手 通用卡片（2 列网格用）
struct TileCard: View {
    let tile: Tile
    /// 只有首页「编辑精选」才在标题下面带一行副标题
    var showSub: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay(KCover(url: tile.cover, radius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(tile.name)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(T.text)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if showSub && !tile.sub.isEmpty {
                Text(tile.sub).font(.system(size: 11)).foregroundColor(T.sub).lineLimit(1)
            }
        }
    }
}

/// 歌单广场 / 首页编辑精选通用的 3 列方图卡片
struct PlazaCard: View {
    let tile: Tile
    /// 封面底部是否画「▶ 播放量」角标（首页编辑精选不画）
    var showPlayCount: Bool = true
    /// 标题下面是否再带一行副标题（只有首页要）
    var showSub: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay(KCover(url: tile.cover, radius: 10))
                .overlay(alignment: .bottom) {
                    if showPlayCount {
                        HStack(spacing: 3) {
                            if tile.playCount > 0 {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 8, weight: .bold))
                                Text(numText(tile.playCount))
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .padding(.bottom, 6)
                        .background(
                            LinearGradient(
                                colors: [Color.black.opacity(0.0), Color.black.opacity(0.45)],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            Text(tile.name)
                .font(.system(size: 13))
                .foregroundColor(T.text)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            if showSub && !tile.sub.isEmpty {
                Text(tile.sub)
                    .font(.system(size: 11))
                    .foregroundColor(T.sub)
                    .lineLimit(1)
            }
        }
    }
}

/// 歌曲行
struct SongRow: View {
    let song: Song
    let index: Int
    let songs: [Song]
    /// 队列页里「来自：xxx」用的来源名
    var source: String = "歌曲列表"
    /// 歌单详情那种大行（封面 56）
    var large: Bool = false
    /// 多选模式：行首换成选择框，点整行只做勾选
    var selecting: Bool = false
    var selected: Bool = false
    var onToggleSelect: (() -> Void)? = nil
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: Store

    private var playing: Bool { player.current?.hash == song.hash }
    private var fav: Bool { store.isFav(song.hash) }

    var body: some View {
        HStack(spacing: 12) {
            if selecting {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21))
                    .foregroundColor(selected ? T.accent : T.sub.opacity(0.5))
                    .frame(width: 24)
            }

            KCover(url: song.cover, size: large ? 56 : 44, radius: 8)
                .overlay {
                    if playing && !selecting {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.38))
                            .overlay(
                                Image(systemName: "waveform")
                                    .font(.system(size: large ? 18 : 15, weight: .semibold))
                                    .foregroundColor(.white)
                            )
                    }
                }

            VStack(alignment: .leading, spacing: large ? 3 : 2) {
                Text(song.name)
                    .font(.system(size: large ? 17 : 14, weight: large ? .semibold : .medium))
                    .foregroundColor(playing ? T.accent : T.text)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(song.singer).font(.system(size: large ? 12 : 11)).foregroundColor(T.dim).lineLimit(1)
                    if song.album.isEmpty == false {
                        Text("·").font(.system(size: large ? 12 : 11)).foregroundColor(T.sub)
                        Text(song.album).font(.system(size: large ? 12 : 11)).foregroundColor(T.sub).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 4)

            if !selecting {
                Button {
                    store.toggleFav(song.hash)
                } label: {
                    Image(systemName: fav ? "heart.fill" : "heart")
                        .font(.system(size: large ? 18 : 16))
                        .foregroundColor(fav ? T.accent : T.sub)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)

                if large {
                    Menu {
                        Button {
                            player.playNext([song])
                        } label: {
                            Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
                        }
                        Button {
                            player.enqueue([song])
                        } label: {
                            Label("添加到播放队列", systemImage: "text.badge.plus")
                        }
                        Button {
                            DL.shared.download(song)
                        } label: {
                            Label("下载", systemImage: "arrow.down.circle")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(T.sub)
                            .frame(width: 28, height: 30)
                            .contentShape(Rectangle())
                    }
                }
            }
        }
        .padding(.vertical, large ? 9 : 4)
        .contentShape(Rectangle())
        .onTapGesture {
            if selecting {
                onToggleSelect?()
            } else {
                player.play(songs, at: index, from: source)
            }
        }
    }
}

/// 空态 / 加载态
struct Hint: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundColor(T.sub)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
    }
}

// MARK: - 歌曲列表多选（歌单 / 新歌 / 歌手 / 专辑 / 历史 / 收藏 / 下载 / 榜单 通用）

/// 多选状态：勾选集合 + 是否进入多选态
final class SelectModel: ObservableObject {
    @Published var selecting = false
    @Published var picked: Set<String> = []

    func toggle(_ hash: String) {
        if picked.contains(hash) { picked.remove(hash) } else { picked.insert(hash) }
    }

    func toggleAll(_ songs: [Song]) {
        if !songs.isEmpty, picked.count >= songs.count {
            picked.removeAll()
        } else {
            picked = Set(songs.map { $0.hash })
        }
    }

    func close() {
        picked.removeAll()
        selecting = false
    }
}

/// 多选态底部操作条：加到队列 / 下载 / 加到歌单
struct SelectActionBar: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: Store
    let pickedSongs: [Song]
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            barButton("加到队列", "text.badge.plus") {
                guard !pickedSongs.isEmpty else { return }
                player.enqueue(pickedSongs)
                onDone()
            }
            barButton("下载", "arrow.down.to.line") {
                pickedSongs.forEach { DL.shared.download($0) }
                onDone()
            }
            barButton("加到歌单", "plus") {
                guard !pickedSongs.isEmpty else { return }
                for s in pickedSongs where !store.isFav(s.hash) {
                    store.favHashes.append(s.hash)
                }
                onDone()
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(
            T.bg.opacity(0.98)
                .overlay(Rectangle().fill(T.line).frame(height: 0.5), alignment: .top)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func barButton(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19))
                Text(title).font(.system(size: 12))
            }
            .foregroundColor(pickedSongs.isEmpty && title != "加到歌单" ? T.sub : T.text)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// 导航栏右侧：常态 播放全部 + 多选入口；多选态 全选 + 完成
struct SelectToolbar: View {
    @ObservedObject var sel: SelectModel
    let allSongs: [Song]
    var playAction: (() -> Void)? = nil

    private var allPicked: Bool { !allSongs.isEmpty && sel.picked.count >= allSongs.count }

    var body: some View {
        HStack(spacing: 14) {
            if sel.selecting {
                Button { sel.toggleAll(allSongs) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: allPicked ? "checkmark.circle.fill" : "circle")
                        Text("全选").font(.system(size: 15, weight: .medium))
                    }
                    .foregroundColor(T.text)
                }
                .buttonStyle(.plain)

                Button { sel.close() } label: {
                    Text("完成").font(.system(size: 16, weight: .semibold)).foregroundColor(T.accent)
                }
                .buttonStyle(.plain)
            } else {
                if let playAction {
                    Button { playAction() } label: {
                        Image(systemName: "play.fill").foregroundColor(T.accent)
                    }
                    .disabled(allSongs.isEmpty)
                }
                Button {
                    sel.picked.removeAll()
                    sel.selecting = true
                } label: {
                    Image(systemName: "list.bullet").foregroundColor(T.dim)
                }
                .buttonStyle(.plain)
                .disabled(allSongs.isEmpty)
            }
        }
    }
}
