import SwiftUI
import UIKit

struct PlaylistView: View {
    let id: String
    let title: String

    @EnvironmentObject var store: Store
    @EnvironmentObject var player: Player

    @State private var info: PlInfo?
    @State private var songs: [Song] = []
    @State private var total = 0
    @State private var page = 1
    @State private var loading = false
    @State private var end = false
    @State private var comments: [CommentItem] = []
    @State private var commentCount = 0
    @State private var similar: [Tile] = []

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                header
                ForEach(Array(songs.enumerated()), id: \.element.id) { i, s in
                    SongRow(song: s, index: i, songs: songs, source: title)
                    Divider().background(T.line).padding(.leading, 76)
                }
                if !end && !songs.isEmpty {
                    Button {
                        page += 1
                        load()
                    } label: {
                        Text(loading ? "加载中…" : "加载更多")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(T.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.plain)
                }
                if songs.isEmpty { Hint(text: loading ? "加载中…" : "没读到歌曲，返回重进试试") }
                if !comments.isEmpty { commentBlock }
                if !similar.isEmpty { similarBlock }
            }
            .padding(.bottom, 92)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if songs.isEmpty { load() } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                KCover(url: info?.cover ?? "", size: 112, radius: 12)
                VStack(alignment: .leading, spacing: 8) {
                    Text(info?.name ?? title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(T.text)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        if let pic = info?.userPic, !pic.isEmpty {
                            KCover(url: pic, size: 18, radius: 9)
                        }
                        Text(info?.user ?? "酷狗用户")
                            .font(.system(size: 12)).foregroundColor(T.dim).lineLimit(1)
                    }
                    if let tags = info?.tags, !tags.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(tags.prefix(3)) { t in
                                Text(t.name)
                                    .font(.system(size: 10))
                                    .foregroundColor(T.dim)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(T.fill, in: Capsule())
                            }
                        }
                    }
                    Text(metaText)
                        .font(.system(size: 11)).foregroundColor(T.sub)
                }
                Spacer(minLength: 0)
            }

            if let info = info {
                NavigationLink(destination: PlaylistInfoView(info: info)) {
                    HStack(spacing: 6) {
                        Image(systemName: "text.alignleft").font(.system(size: 11)).foregroundColor(T.sub)
                        Text(info.intro.isEmpty ? "共 \(info.count) 首歌曲" : info.intro)
                            .font(.system(size: 12))
                            .foregroundColor(T.dim)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 10)).foregroundColor(T.sub)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(T.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    if !songs.isEmpty { player.play(songs, at: 0, from: title) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                        Text("播放全部").font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(T.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    songs.forEach { if !store.isFav($0.hash) { store.favHashes.append($0.hash) } }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "heart").font(.system(size: 13))
                        Text("收藏全部").font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(T.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(T.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(T.line, lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }

            HStack {
                Text("\(total > 0 ? total : songs.count) 首歌曲")
                    .font(.system(size: 16, weight: .bold)).foregroundColor(T.text)
                Spacer()
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var commentBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("精彩评论").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                if commentCount > 0 {
                    Text(numText(commentCount))
                        .font(.system(size: 11))
                        .foregroundColor(T.sub)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(T.fill, in: Capsule())
                }
                Spacer()
                NavigationLink(destination: CommentsView(target: .playlist(id))) {
                    HStack(spacing: 2) {
                        Text("查看全部").font(.system(size: 12))
                        Image(systemName: "chevron.right").font(.system(size: 10))
                    }
                    .foregroundColor(T.accent)
                }
                .buttonStyle(.plain)
            }
            ForEach(Array(comments.prefix(5))) { c in
                HStack(alignment: .top, spacing: 9) {
                    KCover(url: c.avatar, size: 28, radius: 14)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.user.isEmpty ? "酷狗用户" : c.user)
                            .font(.system(size: 11)).foregroundColor(T.dim).lineLimit(1)
                        Text(c.content)
                            .font(.system(size: 13)).foregroundColor(T.text).lineLimit(3)
                        if !c.time.isEmpty {
                            Text(c.time).font(.system(size: 10)).foregroundColor(T.sub)
                        }
                    }
                    Spacer(minLength: 0)
                    if !c.likes.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "heart").font(.system(size: 9))
                            Text(c.likes).font(.system(size: 10))
                        }
                        .foregroundColor(T.sub)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
    }

    private var similarBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("相似歌单").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(similar) { t in
                        NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                            VStack(alignment: .leading, spacing: 6) {
                                KCover(url: t.cover, size: 104, radius: 12)
                                Text(t.name)
                                    .font(.system(size: 12))
                                    .foregroundColor(T.text)
                                    .lineLimit(2)
                                Text(t.sub).font(.system(size: 10)).foregroundColor(T.sub)
                            }
                            .frame(width: 104, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 20)
        .padding(.bottom, 8)
    }

    private var metaText: String {
        var parts: [String] = []
        if let c = info?.count, c > 0 { parts.append("\(c) 首") }
        if let c = info?.collects, c > 0 { parts.append("收藏 " + numText(c)) }
        return parts.joined(separator: " · ")
    }

    private func load() {
        guard !loading else { return }
        loading = true
        Api.shared.playlistPage(id: id, page: page) { p in
            loading = false
            let first = (page == 1)
            if let i = p.info { info = i }
            total = p.total
            if p.songs.isEmpty { end = true }
            var seen = Set(songs.map { $0.hash })
            for s in p.songs where !seen.contains(s.hash) {
                songs.append(s)
                seen.insert(s.hash)
            }
            if first && comments.isEmpty { loadSide() }
        }
    }

    private func loadSide() {
        Api.shared.playlistComments(id: id, page: 1, size: 6) { n, list in
            if n > 0 { commentCount = n }
            comments = list
        }
        let tag = info?.tags.first?.id ?? "0"
        Api.shared.playlistsByTag(tag, page: 1, size: 12) { list in
            similar = Array(list.filter { $0.id != id }.prefix(8))
        }
    }
}

struct PlaylistInfoView: View {
    let info: PlInfo
    @State private var showFeedback = false

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [T.peachTop, T.peachBottom],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    KCover(url: info.cover, size: UIScreen.main.bounds.width * 0.655, radius: 10)
                        .padding(.top, 18)

                    Text(info.name.isEmpty ? "歌单" : info.name)
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(T.text)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 26)
                        .padding(.top, 16)

                    HStack(spacing: 6) {
                        if !info.userPic.isEmpty {
                            KCover(url: info.userPic, size: 20, radius: 10)
                        }
                        Text(info.user.isEmpty ? "酷狗用户" : info.user)
                            .font(.system(size: 13)).foregroundColor(T.dim)
                    }
                    .padding(.top, 12)

                    if !info.tags.isEmpty {
                        HStack(spacing: 10) {
                            ForEach(info.tags.prefix(4)) { t in
                                Text(t.name)
                                    .font(.system(size: 12))
                                    .foregroundColor(T.text)
                                    .padding(.horizontal, 14).padding(.vertical, 7)
                                    .background(T.chip, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                        .padding(.top, 14)
                    }

                    Text(info.intro.isEmpty ? "这个歌单还没有简介" : info.intro)
                        .font(.system(size: 15))
                        .foregroundColor(info.intro.isEmpty ? T.muted : T.text)
                        .multilineTextAlignment(.center)
                        .lineSpacing(8)
                        .padding(.horizontal, 26)
                        .padding(.top, 18)

                    Text(info.created.isEmpty ? "" : "歌单创建于 " + info.created)
                        .font(.system(size: 12))
                        .foregroundColor(T.muted)
                        .padding(.top, 18)
                        .padding(.bottom, 40)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .alert("反馈", isPresented: $showFeedback) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("这里只展示歌单简介。举报或反馈建议走酷狗 App 内的入口，自建接口没有该功能。")
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showFeedback = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "bubble.left")
                        Text("反馈").font(.system(size: 13))
                    }
                    .foregroundColor(T.text)
                }
            }
        }
    }
}
