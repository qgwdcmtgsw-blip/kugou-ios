import SwiftUI

/// 歌单 / 榜单 / 歌手 通用卡片（2 列网格用）
struct TileCard: View {
    let tile: Tile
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
            Text(tile.sub).font(.system(size: 11)).foregroundColor(T.sub).lineLimit(1)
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
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 12) {
            // 不显示序号，只在正在播放的那行放一个小喇叭，宽度固定以免歌词左右跳
            ZStack {
                if player.current?.hash == song.hash {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(T.accent)
                }
            }
            .frame(width: 14)
            KCover(url: song.cover, size: large ? 56 : 44, radius: large ? 10 : 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.name)
                    .font(.system(size: large ? 15 : 14, weight: .medium))
                    .foregroundColor(player.current?.hash == song.hash ? T.accent : T.text)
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
            Button {
                store.toggleFav(song.hash)
            } label: {
                Image(systemName: store.isFav(song.hash) ? "heart.fill" : "heart")
                    .font(.system(size: 16))
                    .foregroundColor(store.isFav(song.hash) ? T.accent : T.sub)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { player.play(songs, at: index, from: source) }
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
