import SwiftUI

/// 风格推荐列表（/everyday/style/recommend 拉到的 30 首）
struct StyleView: View {
    let title: String
    let songs: [Song]

    @EnvironmentObject var player: Player
    @StateObject private var sel = SelectModel()

    private var pickedSongs: [Song] { songs.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                head
                ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                    SongRow(
                        song: s,
                        index: i,
                        songs: songs,
                        source: title,
                        large: true,
                        selecting: sel.selecting,
                        selected: sel.picked.contains(s.hash),
                        onToggleSelect: { sel.toggle(s.hash) }
                    )
                    .padding(.leading, 16)
                    .padding(.trailing, 16)
                }
                if songs.isEmpty { Hint(text: "这次没挑到歌，过会儿再进") }
            }
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .kNav(title.isEmpty ? "风格推荐" : title)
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
    }

    private var head: some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.brandGradient)
                Image(systemName: "sparkles")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: 62, height: 62)
            VStack(alignment: .leading, spacing: 4) {
                Text(title.isEmpty ? "风格推荐" : title)
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundColor(T.text)
                    .lineLimit(1)
                Text("\(songs.count) 首 · 按语种与心情挑的")
                    .font(.system(size: 11))
                    .foregroundColor(T.sub)
            }
            Spacer(minLength: 0)
            Button {
                guard !songs.isEmpty else { return }
                player.play(songs, at: 0, from: title)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 12, weight: .bold))
                    Text("播放").font(.system(size: 13, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 15)
                .frame(height: 36)
                .background(T.brandGradient, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(songs.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }
}
