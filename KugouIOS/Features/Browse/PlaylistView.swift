import SwiftUI
import UIKit
import NukeUI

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
    @State private var followed = false
    @State private var favPl = false
    @State private var reversed = false
    /// 多选模式
    @State private var selecting = false
    @State private var picked: Set<String> = []
    @State private var showFavDone = false

    @Environment(\.dismiss) private var dismiss
    @State private var countY: CGFloat = 9999
    @State private var safeTop: CGFloat = 47
    private let topRowH: CGFloat = 44
    private var pinned: Bool { countY < safeTop + topRowH }

    private var list: [Song] { reversed ? Array(songs.reversed()) : songs }
    private var totalCount: Int { total > 0 ? total : songs.count }
    private var pickedSongs: [Song] { songs.filter { picked.contains($0.hash) } }
    private var allPicked: Bool { !songs.isEmpty && picked.count >= songs.count }

    var body: some View {
        ZStack(alignment: .top) {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                hero
                infoBlock
                LazyVStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                        SongRow(
                            song: s,
                            index: i,
                            songs: list,
                            source: title,
                            large: true,
                            selecting: selecting,
                            selected: picked.contains(s.hash),
                            onToggleSelect: { togglePick(s.hash) }
                        )
                        .padding(.leading, 22)
                        .padding(.trailing, 16)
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
                }
                if !similar.isEmpty { similarBlock }
                if !comments.isEmpty { commentBlock }
            }
            .padding(.bottom, 156)
        }
        .coordinateSpace(name: "pl")
        .background(T.bg.ignoresSafeArea())
        .ignoresSafeArea(edges: .top)
        .onPreferenceChange(CountYKey.self) { countY = $0 }
        topBar
        }
        .overlay(alignment: .bottom) {
            if selecting { actionBar.transition(.move(edge: .bottom)) }
        }
        .navigationBarHidden(true)
        .animation(.easeInOut(duration: 0.18), value: selecting)
        .onChange(of: selecting) { v in
            // 多选态先藏 mini 播放条，选完再放回来，避免挡住底部「加到队列/下载/加到歌单」
            Player.shared.miniBarHidden = v
        }
        .onDisappear { Player.shared.miniBarHidden = false }
        .alert("已加入「我喜欢」", isPresented: $showFavDone) {
            Button("好", role: .cancel) {}
        }
        .onAppear {
            if songs.isEmpty { load() }
            favPl = store.isFavPlaylist(id)
            if let w = UIApplication.shared.windows.first { safeTop = w.safeAreaInsets.top }
        }
    }

    // MARK: 多选

    private func togglePick(_ hash: String) {
        if picked.contains(hash) { picked.remove(hash) } else { picked.insert(hash) }
    }

    private func toggleAll() {
        if allPicked {
            picked.removeAll()
        } else {
            picked = Set(songs.map { $0.hash })
        }
    }

    private var actionBar: some View {
        HStack(spacing: 0) {
            barButton("加到队列", "text.badge.plus") {
                guard !pickedSongs.isEmpty else { return }
                player.enqueue(pickedSongs)
                closeSelect()
            }
            barButton("下载", "arrow.down.to.line") {
                pickedSongs.forEach { DL.shared.download($0) }
                closeSelect()
            }
            barButton("加到歌单", "plus") {
                guard !pickedSongs.isEmpty else { return }
                for s in pickedSongs where !store.isFav(s.hash) { store.favHashes.append(s.hash) }
                showFavDone = true
                closeSelect()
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

    private func closeSelect() {
        picked.removeAll()
        selecting = false
    }

    // MARK: 顶部吸附栏

    private var topBar: some View {
        VStack(spacing: 0) {
            if selecting {
                // 多选态：全选（已选/总数）+ 完成
                HStack(spacing: 8) {
                    Button { toggleAll() } label: {
                        HStack(spacing: 8) {
                            Image(systemName: allPicked ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 21))
                                .foregroundColor(allPicked ? T.accent : T.sub.opacity(0.5))
                            Text("全选")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(T.text)
                            Text("（\(picked.count)/\(totalCount)首）")
                                .font(.system(size: 14))
                                .foregroundColor(T.dim)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    Button { closeSelect() } label: {
                        Text("完成")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 13)
                            .frame(height: 30)
                            .background(T.brandGradient, in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .frame(height: topRowH)
            } else {
                HStack(spacing: 8) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(T.text)
                            .frame(width: 32, height: 32)
                            .background(T.fill, in: Circle())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if pinned {
                        Text(info?.name ?? title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(T.text)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .frame(height: topRowH)

                if pinned {
                    countBar
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }
            }
        }
        .background(
            ((pinned || selecting) ? T.bg : Color.clear)
                .ignoresSafeArea(edges: .top)
        )
        .animation(.easeInOut(duration: 0.16), value: pinned)
    }

    // MARK: 头图（封面模糊大图 + 大标题）

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            LazyImage(url: URL(string: coverBig(info?.cover ?? ""))) { state in
                if let img = state.image {
                    img.resizable().scaledToFill()
                } else {
                    T.fill
                }
            }
            .frame(height: 268)
            .frame(maxWidth: .infinity)
            .clipped()

            // 1) 底部压暗：封面什么颜色都有，白字只有靠这层才稳定可读
            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.0), location: 0.42),
                    .init(color: Color.black.opacity(0.58), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 268)

            // 2) 最后一小段融回页面底色，避免图片下边出现硬边
            LinearGradient(
                stops: [
                    .init(color: T.bg.opacity(0.0), location: 0.90),
                    .init(color: T.bg, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 268)

            Text(info?.name ?? title)
                .font(.system(size: 24, weight: .heavy))
                .foregroundColor(.white)
                .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 1)
                .lineSpacing(3)
                .lineLimit(2)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
        .frame(height: 268)
    }

    // MARK: 资料区

    private var infoBlock: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                if let pic = info?.userPic, !pic.isEmpty {
                    KCover(url: pic, size: 24, radius: 12)
                }
                Text(info?.user ?? "酷狗用户")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(T.text)
                    .lineLimit(1)
                Button { followed.toggle() } label: {
                    Text(followed ? "已关注" : "关注")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(followed ? T.dim : T.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .overlay(Capsule().stroke(T.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }

            if let info = info {
                NavigationLink(destination: PlaylistInfoView(info: info)) {
                    HStack(spacing: 8) {
                        Image(systemName: "headphones")
                            .font(.system(size: 12))
                            .foregroundColor(T.sub)
                        if info.playCount > 0 {
                            Text(playText(info.playCount))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(T.dim)
                        }
                        Text(info.intro.isEmpty ? "这个歌单还没有简介" : info.intro)
                            .font(.system(size: 12))
                            .foregroundColor(T.dim)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(T.sub)
                    }
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                Button {
                    guard !list.isEmpty else { return }
                    player.play(list, at: 0, from: title)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                        Text("播放全部").font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(T.accent, in: RoundedRectangle(cornerRadius: T.r.cover, style: .continuous))
                }
                .buttonStyle(KPressStyle())

                Button {
                    store.toggleFavPlaylist(id, name: info?.name ?? title, cover: info?.cover ?? "")
                    favPl.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: favPl ? "heart.fill" : "heart").font(.system(size: 14))
                        Text(favPl ? "已收藏" : "收藏").font(.system(size: 15, weight: .medium))
                        if let c = info?.collects, c > 0 {
                            Text(playText(c))
                                .font(.system(size: 12))
                                .foregroundColor(T.sub)
                        }
                    }
                    .foregroundColor(favPl ? T.accent : T.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(T.card, in: RoundedRectangle(cornerRadius: T.r.cover, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: T.r.cover, style: .continuous)
                            .strokeBorder(favPl ? T.accent.opacity(0.45) : T.line, lineWidth: 0.5)
                    )
                }
                .buttonStyle(KPressStyle())
            }

            countBar
                .padding(.top, 4)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: CountYKey.self, value: geo.frame(in: .named("pl")).minY)
                    }
                )
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
    }

    private var countBar: some View {
        HStack(spacing: 22) {
            Text("\(totalCount)首歌曲")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(T.text)
            Spacer(minLength: 0)

            // 1. 评论
            NavigationLink(destination: CommentsView(target: .playlist(id))) {
                Image(systemName: "bubble.left")
                    .font(.system(size: 17))
                    .foregroundColor(T.dim)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // 2. 正序 / 倒序
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { reversed.toggle() }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 17))
                    .foregroundColor(reversed ? T.accent : T.dim)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // 3. 多选
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    selecting = true
                    picked.removeAll()
                }
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 17))
                    .foregroundColor(T.dim)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func playText(_ n: Int) -> String {
        if n >= 100_000_000 { return String(format: "%.1f亿", Double(n) / 100_000_000) }
        if n >= 10_000 { return String(format: "%.0f万", Double(n) / 10_000) }
        return "\(n)"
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
        VStack(alignment: .leading, spacing: 12) {
            Text("相似歌单").font(.system(size: 15, weight: .bold)).foregroundColor(T.text)
                .padding(.horizontal, 16)
            // 两行、每行三张
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                spacing: 14
            ) {
                ForEach(Array(similar.prefix(6))) { t in
                    NavigationLink(destination: PlaylistView(id: t.id, title: t.name)) {
                        VStack(alignment: .leading, spacing: 6) {
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(KCover(url: t.cover, radius: 10))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text(t.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(T.text)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(t.sub).font(.system(size: 10)).foregroundColor(T.sub).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, 20)
        .padding(.bottom, 8)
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
            // 背景：封面大图毛玻璃模糊后铺底，仅作背景，前景封面保留清晰大图
            LazyImage(url: URL(string: coverBig(info.cover))) { state in
                if let img = state.image {
                    img.resizable().scaledToFill()
                } else {
                    T.fill
                }
            }
            .frame(width: UIScreen.main.bounds.width, height: UIScreen.main.bounds.height)
            .blur(radius: 40)
            .overlay(T.bg.opacity(0.72))
            .clipped()
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    KCover(url: info.cover, size: UIScreen.main.bounds.width * 0.655, radius: 10)
                        .padding(.top, 100)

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
                                    .background(T.fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
        .frame(maxWidth: .infinity)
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

private struct CountYKey: PreferenceKey {
    static var defaultValue: CGFloat = 9999
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}
