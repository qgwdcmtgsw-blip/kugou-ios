import SwiftUI

/// 评论目标：歌单（/comment/playlist）或歌曲（/comment/music）
enum CommentTarget {
    case playlist(String)
    case music(String)

    var key: String {
        switch self {
        case .playlist(let id): return "pl-" + id
        case .music(let id): return "mu-" + id
        }
    }
}

struct CommentsView: View {
    let target: CommentTarget
    var onClose: (() -> Void)? = nil
    /// nil = 跟随 App 主题（T.* 动态色）；true/false = 显式浅 / 深（播放页里被强制深色时用）
    var light: Bool? = nil
    /// 贴到屏幕底部时，额外留出安全区高度，避免被 home 条压住
    var bottomInset: CGFloat = 0

    @State private var items: [CommentItem] = []
    @State private var count = 0
    @State private var page = 1
    @State private var loading = false
    @State private var end = false
    @State private var loaded = false
    /// 楼层评论缓存：评论 id -> 回复列表
    @State private var replies: [String: [CommentItem]] = [:]
    @State private var repliesFailed: Set<String> = []
    @State private var openTid = ""
    @State private var loadingTid = ""

    // MARK: 配色（不给 light 就沿用全局动态色）

    private var bg: Color {
        if let l = light { return l ? Color(hex: 0xF4F6F8) : Color(hex: 0x0E1013) }
        return T.bg
    }
    private var txt: Color {
        if let l = light { return l ? Color(hex: 0x121620) : Color(hex: 0xF2F4F8) }
        return T.text
    }
    private var dim: Color {
        if let l = light { return l ? Color(hex: 0x64708A) : Color(hex: 0x9AA5BA) }
        return T.dim
    }
    private var sub: Color {
        if let l = light { return l ? Color(hex: 0x8A93A6) : Color(hex: 0x7C8798) }
        return T.sub
    }
    private var fill: Color {
        if let l = light { return l ? Color(hex: 0xEDF1F5) : Color(hex: 0x232932) }
        return T.fill
    }
    private var line: Color {
        if let l = light { return l ? Color(hex: 0xE6EAF0) : Color(hex: 0x262C36) }
        return T.line
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().background(line)
            if items.isEmpty {
                Hint(text: loading ? "加载中…" : "还没有人评论")
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { c in
                            VStack(spacing: 6) {
                                row(c)
                                if !c.tid.isEmpty, openTid == c.tid { repliesBlock(c) }
                            }
                        }
                        if !end {
                            Button {
                                page += 1
                                load()
                            } label: {
                                Text(loading ? "加载中…" : "加载更多评论")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(T.accent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 24 + bottomInset)
                }
            }
        }
        .background(bg.ignoresSafeArea())
        .onAppear { if !loaded { load() } }
    }

    private var header: some View {
        HStack(spacing: 9) {
            Text("评论").font(.system(size: 18, weight: .heavy)).foregroundColor(txt)
            if count > 0 {
                Text(numText(count))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(T.accent)
                    .padding(.horizontal, 8).padding(.vertical, 2.5)
                    .background(T.accentSoft, in: Capsule())
            }
            Spacer()
            if let close = onClose {
                Button { close() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(dim)
                        .frame(width: 30, height: 30)
                        .background(fill, in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private func row(_ c: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 11) {
            KCover(url: c.avatar, size: 36, radius: 18)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(c.user.isEmpty ? "酷狗用户" : c.user)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(dim)
                        .lineLimit(1)
                    if !c.time.isEmpty {
                        Text(c.time).font(.system(size: 10)).foregroundColor(sub)
                    }
                    Spacer(minLength: 0)
                    if !c.likes.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "heart.fill").font(.system(size: 10))
                            Text(c.likes).font(.system(size: 10))
                        }
                        .foregroundColor(sub)
                    }
                }
                Text(c.content)
                    .font(.system(size: 14))
                    .foregroundColor(txt)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(fill.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { if c.replies > 0 { toggleFloor(c) } }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    // MARK: 楼层评论

    private func toggleFloor(_ c: CommentItem) {
        if openTid == c.tid {
            openTid = ""
            return
        }
        openTid = c.tid
        if replies[c.tid] != nil { return }
        loadingTid = c.tid
        Api.shared.floorComments(thread: c.thread, tid: c.tid) { list, ok in
            replies[c.tid] = list
            if !ok { repliesFailed.insert(c.tid) }
            loadingTid = ""
        }
    }

    @ViewBuilder
    private func repliesBlock(_ c: CommentItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if loadingTid == c.tid, (replies[c.tid] ?? []).isEmpty {
                Text("加载回复…")
                    .font(.system(size: 11))
                    .foregroundColor(sub)
            } else if repliesFailed.contains(c.tid) {
                Text("回复暂时读不到，下拉刷新再试")
                    .font(.system(size: 11))
                    .foregroundColor(sub)
            } else if let list = replies[c.tid], list.isEmpty {
                Text("这条评论还没有回复")
                    .font(.system(size: 11))
                    .foregroundColor(sub)
            } else if let list = replies[c.tid] {
                ForEach(list) { r in replyRow(r) }
            }
        }
        .padding(.leading, 34)
        .padding(.trailing, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill.opacity(0.22), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 14)
    }

    private func replyRow(_ r: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            KCover(url: r.avatar, size: 26, radius: 13)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(r.user.isEmpty ? "酷狗用户" : r.user)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(dim)
                        .lineLimit(1)
                    if !r.time.isEmpty {
                        Text(r.time).font(.system(size: 9)).foregroundColor(sub).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                Text(r.content)
                    .font(.system(size: 13))
                    .foregroundColor(txt)
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        loaded = true
        let done: (Int, [CommentItem]) -> Void = { total, list in
            loading = false
            if total > 0 { count = total }
            if list.isEmpty { end = true }
            var seen = Set(items.map { $0.id })
            for c in list {
                _ = seen.insert(c.id)
                items.append(c)
            }
        }
        switch target {
        case .playlist(let id):
            Api.shared.playlistComments(id: id, page: page, size: 20, done)
        case .music(let id):
            Api.shared.musicComments(albumAudioId: id, page: page, done)
        }
    }
}
