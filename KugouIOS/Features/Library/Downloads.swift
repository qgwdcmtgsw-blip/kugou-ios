import SwiftUI

// MARK: - 下载器（存沙盒 Documents/Downloads）

final class DL: ObservableObject {
    static let shared = DL()

    @Published var active: [String] = []
    private var tasks: [String: URLSessionDownloadTask] = [:]

    static func folder() -> URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("Downloads", isDirectory: true)
        if !FileManager.default.fileExists(atPath: d.path) {
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        return d
    }

    static func path(hash: String) -> String {
        folder().appendingPathComponent(hash + ".mp3").path
    }

    /// 下载时顺手缓存的封面（离线也要能显示）
    static func coverPath(hash: String) -> String {
        folder().appendingPathComponent(hash + ".jpg").path
    }

    /// 下载时顺手缓存的 LRC 歌词
    static func lyricPath(hash: String) -> String {
        folder().appendingPathComponent(hash + ".lrc").path
    }

    /// 读本地缓存的歌词：(文本, 是否 KRC 逐字格式)，没有返回 nil
    static func localLyric(_ hash: String) -> (text: String, isKrc: Bool)? {
        let p = lyricPath(hash: hash)
        guard FileManager.default.fileExists(atPath: p) else { return nil }
        var t = (try? String(contentsOfFile: p, encoding: .utf8)) ?? ""
        guard !t.isEmpty else { return nil }
        if t.hasPrefix("#krc\n") {
            t = String(t.dropFirst("#krc\n".count))
            return (t, true)
        }
        return (t, false)
    }

    /// 磁盘上的本地封面路径，没有返回 nil
    static func localCover(_ hash: String) -> String? {
        let p = coverPath(hash: hash)
        return FileManager.default.fileExists(atPath: p) ? p : nil
    }

    func isDownloaded(_ hash: String) -> Bool {
        FileManager.default.fileExists(atPath: DL.path(hash: hash))
    }

    func isBusy(_ hash: String) -> Bool { active.contains(hash) }

    func download(_ song: Song) {
        guard !isDownloaded(song.hash), !isBusy(song.hash) else { return }
        active.append(song.hash)
        Api.shared.songUrl(hash: song.hash) { [weak self] link in
            guard let self = self else { return }
            guard let link = link, let u = URL(string: link) else {
                self.finish(song.hash)
                return
            }
            let t = URLSession.shared.downloadTask(with: u) { tmp, _, err in
                guard let tmp = tmp, err == nil else {
                    DispatchQueue.main.async { self.finish(song.hash) }
                    return
                }
                let dest = URL(fileURLWithPath: DL.path(hash: song.hash))
                try? FileManager.default.removeItem(at: dest)
                try? FileManager.default.moveItem(at: tmp, to: dest)

                // 离线也得有封面和歌词：下载时把封面图、LRC 一起落盘
                var cover = song.cover
                if song.cover.hasPrefix("http"), let cu = URL(string: song.cover),
                   let data = try? Data(contentsOf: cu) {
                    let cp = DL.coverPath(hash: song.hash)
                    if (try? data.write(to: URL(fileURLWithPath: cp))) != nil {
                        cover = cp
                    }
                }
                Api.shared.lyric(hash: song.hash, mixSongId: song.mixSongId, albumAudioId: song.albumAudioId, name: song.name, singer: song.singer, duration: song.duration) { text, isKrc in
                    if !text.isEmpty {
                        let content = isKrc ? "#krc\n" + text : text
                        try? content.write(toFile: DL.lyricPath(hash: song.hash), atomically: true, encoding: .utf8)
                    }
                }

                var s = song
                s.localFile = dest.path
                s.cover = cover
                DispatchQueue.main.async {
                    Store.shared.addDownload(s)
                    self.finish(song.hash)
                }
            }
            t.resume()
            self.tasks[song.hash] = t
        }
    }

    private func finish(_ hash: String) {
        tasks[hash] = nil
        active.removeAll { $0 == hash }
    }
}

// MARK: - 本地音乐

struct DownloadsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var player: Player
    @ObservedObject var dl = DL.shared
    @StateObject private var sel = SelectModel()

    private var list: [Song] { store.downloads }
    private var pickedSongs: [Song] { list.filter { sel.picked.contains($0.hash) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if list.isEmpty {
                    Hint(text: dl.active.isEmpty ? "还没有下载。播放页「更多」里有下载按钮" : "正在下载…")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, s in
                            HStack(spacing: 4) {
                                SongRow(
                                    song: s,
                                    index: i,
                                    songs: list,
                                    large: true,
                                    selecting: sel.selecting,
                                    selected: sel.picked.contains(s.hash),
                                    onToggleSelect: { sel.toggle(s.hash) }
                                )
                                if !sel.selecting {
                                    Button {
                                        store.removeDownload(s.hash)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 14))
                                            .foregroundColor(T.sub)
                                            .frame(width: 34, height: 34)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.leading, 16)
                            .padding(.trailing, 10)
                        }
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 156)
        }
        .background(T.bg.ignoresSafeArea())
        .kNav("本地音乐")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                SelectToolbar(sel: sel, allSongs: list) {
                    player.play(list, at: 0, from: "本地音乐")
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
}

// MARK: - 私人电台

struct RadioView: View {
    @ObservedObject var player = Player.shared
    @State private var loading = true
    @State private var note = ""

    private var side: CGFloat { UIScreen.main.bounds.width - 140 }

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 8)

            if let s = player.current {
                KCover(url: s.cover, size: side, radius: 24).kShadow()
                VStack(spacing: 5) {
                    Text(s.name)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(T.text)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(s.singer).font(.system(size: 13)).foregroundColor(T.dim).lineLimit(1)
                    Text("私人电台 · 按你的口味连着放").font(.system(size: 11)).foregroundColor(T.sub)
                }
                .padding(.horizontal, 24)
            } else {
                Spacer(minLength: 20)
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 40))
                    .foregroundColor(T.accent.opacity(0.5))
                Text(note.isEmpty ? (loading ? "正在为你选歌…" : "电台没拉到歌") : note)
                    .font(.system(size: 13))
                    .foregroundColor(T.dim)
                Spacer(minLength: 20)
            }

            Spacer(minLength: 4)

            HStack(spacing: 46) {
                Button { fetch() } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 20))
                        .foregroundColor(T.dim)
                }
                .buttonStyle(.plain)

                Button { player.toggle() } label: {
                    ZStack {
                        Circle().fill(T.brandGradient).frame(width: 66, height: 66)
                            .shadow(color: T.accent.opacity(0.35), radius: 14, x: 0, y: 6)
                        Image(systemName: player.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 25, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)

                Button { player.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 20))
                        .foregroundColor(T.dim)
                }
                .buttonStyle(.plain)
            }

            Button { player.next() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "hand.thumbsdown")
                    Text("不喜欢，换一首")
                }
                .font(.system(size: 12))
                .foregroundColor(T.sub)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(T.fill, in: Capsule())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 16)
        }
        .frame(maxWidth: .infinity)
        .background(
            ZStack {
                T.bg
                RadialGradient(colors: [T.accent.opacity(0.18), Color.clear],
                               center: .top, startRadius: 8, endRadius: 340)
            }.ignoresSafeArea()
        )
        .kNav("私人电台")
        .onAppear {
            if player.queueSongs.isEmpty { fetch() }
        }
    }

    private func fetch() {
        loading = true
        note = ""
        Api.shared.personalFm { list in
            loading = false
            guard !list.isEmpty else {
                note = "接口没返回歌，可能登录态失效"
                return
            }
            player.play(list, at: 0, from: "私人电台")
            // 私人 FM 一次只给 5 首，放到尾就再拉一批，避免来回重复这五首
            player.refill = { done in
                Api.shared.personalFm { more in done(more) }
            }
        }
    }
}
