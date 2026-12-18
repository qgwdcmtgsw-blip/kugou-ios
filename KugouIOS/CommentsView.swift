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

    @State private var items: [CommentItem] = []
    @State private var count = 0
    @State private var page = 1
    @State private var loading = false
    @State private var end = false
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().background(T.line)
            if items.isEmpty {
                Hint(text: loading ? "加载中…" : "还没有人评论")
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { c in
                            row(c)
                            Divider().background(T.line).padding(.leading, 58)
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
                    .padding(.bottom, 24)
                }
            }
        }
        .background(T.bg.ignoresSafeArea())
        .onAppear { if !loaded { load() } }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("评论").font(.system(size: 15, weight: .semibold)).foregroundColor(T.text)
            if count > 0 {
                Text(numText(count))
                    .font(.system(size: 11))
                    .foregroundColor(T.sub)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(T.fill, in: Capsule())
            }
            Spacer()
            if let close = onClose {
                Button { close() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(T.dim)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func row(_ c: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            KCover(url: c.avatar, size: 34, radius: 17)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(c.user.isEmpty ? "酷狗用户" : c.user)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(T.dim)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if !c.likes.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "heart").font(.system(size: 10))
                            Text(c.likes).font(.system(size: 10))
                        }
                        .foregroundColor(T.sub)
                    }
                }
                Text(c.content)
                    .font(.system(size: 14))
                    .foregroundColor(T.text)
                    .fixedSize(horizontal: false, vertical: true)
                if !c.time.isEmpty {
                    Text(c.time).font(.system(size: 10)).foregroundColor(T.sub)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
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
