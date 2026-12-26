import SwiftUI

/// 刷歌（/brush）：一屏一首，上下滑换歌
struct BrushView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: Store

    @State private var cards: [BrushCard] = []
    @State private var idx = 0
    @State private var loading = true
    @State private var loadingMore = false

    var body: some View {
        ZStack {
            T.bg.ignoresSafeArea()
            if cards.isEmpty {
                emptyBlock
            } else {
                TabView(selection: $idx) {
                    ForEach(Array(cards.enumerated()), id: \.offset) { i, c in
                        card(c)
                            .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea()
            }
        }
        .overlay(alignment: .top) { topBar }
        .onAppear { if cards.isEmpty { load() } }
        .onChange(of: idx) { v in
            if v >= cards.count - 2 { loadMore() }
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(T.text)
                    .frame(width: 32, height: 32)
                    .background(T.fill, in: Circle())
            }
            .buttonStyle(.plain)
            Text("刷歌")
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(T.text)
            Spacer(minLength: 0)
            if !cards.isEmpty {
                Text("\(idx + 1)/\(cards.count)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(T.dim)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(T.fill, in: Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var emptyBlock: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 34, weight: .bold))
                .foregroundColor(T.accent.opacity(0.7))
            Text(loading ? "正在挑歌…" : "没刷到歌，稍后再试")
                .font(.system(size: 13))
                .foregroundColor(T.dim)
            if !loading {
                Button { load() } label: {
                    Text("再刷一次")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .frame(height: 38)
                        .background(T.brandGradient, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func card(_ c: BrushCard) -> some View {
        ZStack {
            KCover(url: c.song.cover, size: UIScreen.main.bounds.width, radius: 0)
                .blur(radius: 42)
                .opacity(0.5)
            LinearGradient(colors: [T.bg.opacity(0.2), T.bg.opacity(0.92)],
                           startPoint: .top, endPoint: .bottom)

            VStack(spacing: 0) {
                Spacer(minLength: 70)
                KCover(url: c.song.cover, size: 232, radius: 24)
                    .kShadow()
                VStack(spacing: 8) {
                    Text(c.song.name)
                        .font(.system(size: 23, weight: .heavy))
                        .foregroundColor(T.text)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(c.song.singer)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(T.accentDeep)
                        .lineLimit(1)
                    if !c.text.isEmpty {
                        Text(c.text)
                            .font(.system(size: 12))
                            .foregroundColor(T.dim)
                            .lineSpacing(3)
                            .lineLimit(3)
                            .multilineTextAlignment(.center)
                    }
                    HStack(spacing: 16) {
                        if !c.likes.isEmpty { stat("heart.fill", c.likes) }
                        if !c.comments.isEmpty { stat("bubble.left.fill", c.comments) }
                        if c.song.duration > 0 { stat("clock.fill", mmss(c.song.duration)) }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 30)
                .padding(.top, 18)

                Spacer(minLength: 12)

                HStack(spacing: 14) {
                    Button { store.toggleFav(c.song.hash) } label: {
                        Image(systemName: store.isFav(c.song.hash) ? "heart.fill" : "heart")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(store.isFav(c.song.hash) ? T.accent : T.dim)
                            .frame(width: 48, height: 48)
                            .background(T.fill, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        player.play([c.song], at: 0, from: "刷歌")
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                            Text("播放").font(.system(size: 15, weight: .bold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(T.brandGradient, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button { player.enqueue([c.song]) } label: {
                        Image(systemName: "text.badge.plus")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(T.dim)
                            .frame(width: 48, height: 48)
                            .background(T.fill, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 26)

                Text("上滑换一首")
                    .font(.system(size: 11))
                    .foregroundColor(T.sub)
                    .padding(.top, 12)
                    .padding(.bottom, 34)
            }
        }
    }

    private func stat(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10))
            Text(text).font(.system(size: 11))
        }
        .foregroundColor(T.sub)
    }

    private func load() {
        loading = true
        Api.shared.brushCards { list in
            loading = false
            cards = list
            idx = 0
        }
    }

    private func loadMore() {
        guard !loadingMore, !loading else { return }
        loadingMore = true
        Api.shared.brushCards { list in
            loadingMore = false
            var seen = Set(cards.map { $0.song.hash })
            for c in list where !seen.contains(c.song.hash) {
                cards.append(c)
                seen.insert(c.song.hash)
            }
        }
    }
}
