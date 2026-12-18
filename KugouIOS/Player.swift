import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

// MARK: - 歌词

struct LyricLine: Identifiable {
    let id = UUID()
    var time: Double
    var text: String
}

/// LRC 解析：一行可带多个时间标签
func parseLrc(_ raw: String) -> [LyricLine] {
    var out: [LyricLine] = []
    for line in raw.components(separatedBy: "\n") {
        var rest = line.trimmingCharacters(in: .whitespaces)[...]
        var times: [Double] = []
        while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
            let tag = String(rest[rest.index(after: rest.startIndex)..<close])
            if let t = mmssToSec(tag) { times.append(t) }
            rest = rest[rest.index(after: close)...]
        }
        let text = String(rest).trimmingCharacters(in: .whitespaces)
        if text.isEmpty || times.isEmpty { continue }
        for t in times { out.append(LyricLine(time: t, text: text)) }
    }
    return out.sorted { $0.time < $1.time }
}

func mmssToSec(_ tag: String) -> Double? {
    let parts = tag.split(separator: ":")
    guard parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) else { return nil }
    return m * 60 + s
}

final class Player: ObservableObject {
    static let shared = Player()

    @Published var current: Song?
    @Published var playing = false
    @Published var progress: Double = 0
    @Published var currentTime: Int = 0
    @Published var duration: Int = 0
    @Published var showFull = false
    @Published var loading = false
    @Published var lyric: [LyricLine] = []
    @Published var showQueue = false
    @Published var showComments = false

    private var queue: [Song] = []
    private var index = 0

    var queueSongs: [Song] { queue }
    var currentIndex: Int { index }
    private let av = AVPlayer()
    private var timer: Timer?
    private var endObserver: NSObjectProtocol?

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main
        ) { [weak self] _ in
            self?.next(auto: true)
        }
        setupRemote()
    }

    // MARK: 播放控制

    func play(_ songs: [Song], at: Int = 0) {
        guard !songs.isEmpty, at < songs.count else { return }
        queue = songs.map { Store.normalized($0) }
        index = at
        load()
    }

    private func load() {
        let song = queue[index]
        current = song
        Store.shared.addRecent(song)
        loading = true
        progress = 0
        currentTime = 0
        duration = max(song.duration, 0)
        lyric = []
        // 已下载的歌优先读沙盒里缓存的歌词，飞行模式也有词
        if let local = DL.localLyric(song.hash) {
            lyric = parseLrc(local)
        } else {
            Api.shared.lyric(hash: song.hash, albumAudioId: song.albumAudioId, duration: song.duration) { [weak self] text in
                guard let self = self, self.current?.hash == song.hash else { return }
                self.lyric = parseLrc(text)
            }
        }
        let filePath = song.localFile ?? DL.path(hash: song.hash)
        if FileManager.default.fileExists(atPath: filePath) {
            loading = false
            startFile(URL(fileURLWithPath: filePath))
            return
        }
        Api.shared.songUrl(hash: song.hash) { [weak self] url in
            guard let self = self else { return }
            self.loading = false
            guard let s = url, let u = URL(string: s) else {
                self.playing = false
                return
            }
            let item = AVPlayerItem(url: u)
            self.av.replaceCurrentItem(with: item)
            self.av.play()
            self.playing = true
            self.startTimer()
            self.updateNowPlaying()
        }
    }

    /// 本地文件直接播（已下载的歌，断网也能放）
    private func startFile(_ u: URL) {
        av.replaceCurrentItem(with: AVPlayerItem(url: u))
        av.play()
        playing = true
        startTimer()
        updateNowPlaying()
    }

    func toggle() {        if av.timeControlStatus == .playing {
            av.pause()
            playing = false
        } else {
            av.play()
            playing = true
            startTimer()
        }
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        index = (index + 1) % queue.count
        load()
    }

    func prev() {
        guard !queue.isEmpty else { return }
        index = (index - 1 + queue.count) % queue.count
        load()
    }

    func playAt(_ i: Int) {
        guard i >= 0, i < queue.count else { return }
        index = i
        load()
    }

    func seek(to ratio: Double) {
        guard let item = av.currentItem else { return }
        let total = item.duration.seconds
        guard total.isFinite, total > 0 else { return }
        av.seek(to: CMTime(seconds: total * ratio, preferredTimescale: 600))
        progress = ratio
        currentTime = Int(total * ratio)
    }

    /// 点击歌词行时跳转
    func seekTo(sec: Double) {
        guard let item = av.currentItem else { return }
        let total = item.duration.seconds
        guard total.isFinite, total > 0 else { return }
        let t = min(max(sec, 0), total)
        av.seek(to: CMTime(seconds: t, preferredTimescale: 600))
        progress = t / total
        currentTime = Int(t)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            guard let self = self, let item = self.av.currentItem else { return }
            let total = item.duration.seconds
            let now = self.av.currentTime().seconds
            guard total.isFinite, total > 0, now.isFinite else { return }
            self.progress = min(max(now / total, 0), 1)
            self.currentTime = Int(now)
            self.duration = Int(total)
            self.playing = self.av.timeControlStatus == .playing
        }
    }

    // MARK: 锁屏 / 控制中心

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            self?.av.play()
            self?.playing = true
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            self?.av.pause()
            self?.playing = false
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            self?.prev()
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let self = self,
                  let event = e as? MPChangePlaybackPositionCommandEvent,
                  let item = self.av.currentItem else { return .commandFailed }
            self.av.seek(to: CMTime(seconds: event.positionTime, preferredTimescale: 600))
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let s = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: s.name,
            MPMediaItemPropertyArtist: s.singer,
            MPMediaItemPropertyPlaybackDuration: Double(duration),
        ]
        var img: UIImage?
        if s.cover.hasPrefix("/") {
            img = UIImage(contentsOfFile: s.cover)
        } else if let u = URL(string: s.cover), let data = try? Data(contentsOf: u) {
            img = UIImage(data: data)
        }
        if let img = img {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

// MARK: - 底部悬浮播放条

struct MiniBar: View {
    @ObservedObject var player = Player.shared
    var body: some View {
        if let s = player.current {
            HStack(spacing: 10) {
                KCover(url: s.cover, size: 38, radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.name).font(.system(size: 13, weight: .semibold))
                        .foregroundColor(T.text).lineLimit(1)
                    Text(s.singer).font(.system(size: 11)).foregroundColor(T.dim).lineLimit(1)
                }
                Spacer(minLength: 4)
                Button { player.toggle() } label: {
                    Image(systemName: player.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 16, weight: .bold)).foregroundColor(T.text)
                        .frame(width: 32, height: 32)
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 14, weight: .bold)).foregroundColor(T.text)
                        .frame(width: 30, height: 32)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(T.card.opacity(0.98), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(T.line, lineWidth: 0.6)
            )
            .kShadow()
            .contentShape(Rectangle())
            .onTapGesture { player.showFull = true }
        }
    }
}

// MARK: - 播放页（四屏左右滑动：封面 / 歌词 / 更多 / 数据）

struct PlayerView: View {
    @ObservedObject var player = Player.shared
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            T.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                TabView(selection: $page) {
                    PlayerCoverPage().tag(0)
                    PlayerLyricPage().tag(1)
                    PlayerMemoryPage().tag(2)
                    PlayerDataPage().tag(3)
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                bottomBar
            }

            if player.showQueue {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.3).ignoresSafeArea()
                        .onTapGesture { player.showQueue = false }
                    QueuePanel(onClose: { player.showQueue = false })
                        .frame(height: UIScreen.main.bounds.height * 0.62)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 10)
                }
            }

            if player.showComments {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.3).ignoresSafeArea()
                        .onTapGesture { player.showComments = false }
                    CommentsView(target: .music(player.current?.albumAudioId ?? ""),
                                 onClose: { player.showComments = false })
                        .frame(height: UIScreen.main.bounds.height * 0.64)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 10)
                        .padding(.bottom, 10)
                }
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(T.text)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.plain)
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    Circle()
                        .fill(page == i ? T.accent : T.sub.opacity(0.35))
                        .frame(width: page == i ? 6 : 5, height: page == i ? 6 : 5)
                }
            }
            Spacer()
            Color.clear.frame(width: 42, height: 42)
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            Slider(value: Binding(get: { player.progress }, set: { player.seek(to: $0) }), in: 0...1)
                .tint(T.accent)
            HStack {
                Text(mmss(player.currentTime))
                Spacer()
                Text(mmss(player.duration))
            }
            .font(.system(size: 11)).foregroundColor(T.sub)

            HStack(spacing: 40) {
                Button { player.prev() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 23)).foregroundColor(T.text)
                }
                .buttonStyle(.plain)
                Button { player.toggle() } label: {
                    ZStack {
                        Circle().fill(T.accent).frame(width: 62, height: 62)
                        Image(systemName: player.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 23, weight: .bold)).foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 23)).foregroundColor(T.text)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)

            HStack(spacing: 28) {
                Button { player.showQueue = true } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "list.bullet")
                        Text("队列 \(player.queueSongs.count)").font(.system(size: 12))
                    }
                    .foregroundColor(T.dim)
                }
                .buttonStyle(.plain)
                Button { player.showComments = true } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "bubble.left")
                        Text("评论").font(.system(size: 12))
                    }
                    .foregroundColor(T.dim)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
    }
}

// MARK: - 第一屏：封面

struct PlayerCoverPage: View {
    @ObservedObject var player = Player.shared

    private var side: CGFloat { UIScreen.main.bounds.width - 96 }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 4)
            if let s = player.current {
                KCover(url: s.cover, size: side, radius: 22).kShadow()
                VStack(spacing: 6) {
                    Text(s.name)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(T.text)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(s.singer).font(.system(size: 13)).foregroundColor(T.dim).lineLimit(1)
                    if !s.album.isEmpty {
                        Text(s.album).font(.system(size: 11)).foregroundColor(T.sub).lineLimit(1)
                    }
                }
                .padding(.horizontal, 30)
                .padding(.top, 22)
            } else {
                T.fill.frame(width: side, height: side).cornerRadius(22)
            }
            Spacer(minLength: 4)
        }
    }
}

// MARK: - 第二屏：歌词

struct PlayerLyricPage: View {
    @ObservedObject var player = Player.shared

    private var cur: Int {
        player.lyric.lastIndex { $0.time <= Double(player.currentTime) } ?? -1
    }

    var body: some View {
        Group {
            if player.lyric.isEmpty {
                Hint(text: player.current == nil ? "还没在放歌" : "这首歌暂时没有歌词")
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(Array(player.lyric.enumerated()), id: \.element.id) { i, l in
                                Text(l.text)
                                    .font(.system(size: i == cur ? 17 : 15, weight: i == cur ? .semibold : .regular))
                                    .foregroundColor(i == cur ? T.accent : T.dim)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(l.id)
                                    .onTapGesture { player.seekTo(sec: l.time) }
                            }
                        }
                        .padding(.horizontal, 26)
                        .padding(.vertical, 26)
                    }
                    .onChange(of: player.currentTime) { _ in
                        guard cur >= 0, cur < player.lyric.count else { return }
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(player.lyric[cur].id, anchor: .center)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 第三屏：更多（收藏 / 评论 / 队列 / 歌曲信息）

struct PlayerMemoryPage: View {
    @ObservedObject var player = Player.shared
    @ObservedObject var dl = DL.shared
    @EnvironmentObject var store: Store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let s = player.current {
                    HStack(spacing: 12) {
                        KCover(url: s.cover, size: 54, radius: 10)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(T.text)
                                .lineLimit(1)
                            Text(s.singer).font(.system(size: 12)).foregroundColor(T.dim).lineLimit(1)
                            Text("\(mmss(player.duration)) · \(store.quality == "128" ? "128K" : "自动音质")")
                                .font(.system(size: 11)).foregroundColor(T.sub)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .kCard(14)

                    HStack(spacing: 10) {
                        action(store.isFav(s.hash) ? "heart.fill" : "heart",
                               store.isFav(s.hash) ? "已收藏" : "收藏") {
                            store.toggleFav(s.hash)
                        }
                        action("text.bubble", "评论") { player.showComments = true }
                        action("list.bullet", "队列") { player.showQueue = true }
                        action(dl.isDownloaded(s.hash) ? "checkmark.circle.fill" : "arrow.down.circle",
                               dl.isDownloaded(s.hash) ? "已下载" : (dl.isBusy(s.hash) ? "下载中" : "下载")) {
                            DL.shared.download(s)
                        }
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        Text("歌曲信息").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
                        infoRow("专辑", s.album.isEmpty ? "未知" : s.album)
                        infoRow("歌手", s.singer.isEmpty ? "未知" : s.singer)
                        infoRow("时长", mmss(player.duration))
                        infoRow("队列", "\(player.currentIndex + 1) / \(player.queueSongs.count)")
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kCard(14)
                } else {
                    Hint(text: "还没在放歌")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 10)
        }
    }

    private func action(_ icon: String, _ title: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 16)).foregroundColor(T.accent)
                Text(title).font(.system(size: 11)).foregroundColor(T.dim)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .kCard(14)
        }
        .buttonStyle(.plain)
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(k).font(.system(size: 12)).foregroundColor(T.sub).frame(width: 44, alignment: .leading)
            Text(v).font(.system(size: 12)).foregroundColor(T.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 第四屏：数据（音频参数 + 成绩单）

struct PlayerDataPage: View {
    @ObservedObject var player = Player.shared
    @State private var audio: AudioInfo?
    @State private var rank: SongRank?
    @State private var loadedHash = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("音频参数").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
                VStack(spacing: 0) {
                    row("128K 码率", audio.map { $0.bitrate128 > 0 ? "\($0.bitrate128) kbps" : "--" } ?? "--")
                    divider
                    row("320K 码率", audio.map { $0.bitrate320 > 0 ? "\($0.bitrate320) kbps" : "--" } ?? "--")
                    divider
                    row("无损码率", audio.map { $0.bitrateFlac > 0 ? "\($0.bitrateFlac) kbps" : "--" } ?? "--")
                    divider
                    row("128K 体积", audio.map { sizeText($0.size128) } ?? "--")
                    divider
                    row("320K 体积", audio.map { sizeText($0.size320) } ?? "--")
                    divider
                    row("无损体积", audio.map { sizeText($0.sizeFlac) } ?? "--")
                    if let lang = audio?.language, !lang.isEmpty {
                        divider
                        row("语言", lang)
                    }
                    divider
                    row("时长", mmss(player.duration))
                }
                .kCard(14)

                Text("歌曲成绩单").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text)
                if let r = rank, !r.rows.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(r.title1.isEmpty ? "上榜 \(r.platformNum) 个平台" : r.title1)
                            .font(.system(size: 12, weight: .medium)).foregroundColor(T.text)
                        if !r.title2.isEmpty {
                            Text(r.title2).font(.system(size: 11)).foregroundColor(T.sub)
                        }
                        ForEach(r.rows.prefix(10)) { row2 in
                            HStack {
                                Text(row2.platform).font(.system(size: 12)).foregroundColor(T.dim)
                                Spacer()
                                Text(row2.rank > 0 ? "第 \(row2.rank) 名" : "--")
                                    .font(.system(size: 12, weight: .medium)).foregroundColor(T.accent)
                                Text(row2.date).font(.system(size: 10)).foregroundColor(T.sub).frame(width: 76, alignment: .trailing)
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kCard(14)
                } else {
                    Hint(text: "这首歌还没有上榜数据")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 10)
        }
        .onAppear { load() }
        .onChange(of: player.current?.hash) { _ in load() }
    }

    private var divider: some View {
        Divider().background(T.line)
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.system(size: 12)).foregroundColor(T.dim)
            Spacer()
            Text(v).font(.system(size: 12, weight: .medium)).foregroundColor(T.text)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func sizeText(_ bytes: Double) -> String {
        if bytes <= 0 { return "--" }
        let mb = bytes / 1024 / 1024
        if mb >= 1 { return String(format: "%.1f MB", mb) }
        return String(format: "%.0f KB", bytes / 1024)
    }

    private func load() {
        guard let s = player.current else { return }
        if loadedHash == s.hash { return }
        loadedHash = s.hash
        audio = nil
        rank = nil
        Api.shared.audioInfo(hash: s.hash) { a in audio = a }
        Api.shared.songRanking(albumAudioId: s.albumAudioId) { r in rank = r }
    }
}

// MARK: - 播放队列面板

struct QueuePanel: View {
    @ObservedObject var player = Player.shared
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("播放队列").font(.system(size: 15, weight: .semibold)).foregroundColor(T.text)
                Text("\(player.queueSongs.count) 首").font(.system(size: 11)).foregroundColor(T.sub)
                Spacer()
                Button { onClose() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(T.dim)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Divider().background(T.line)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(player.queueSongs.enumerated()), id: \.offset) { i, s in
                        Button { player.playAt(i) } label: {
                            HStack(spacing: 10) {
                                ZStack {
                                    if i == player.currentIndex {
                                        Image(systemName: "speaker.wave.2.fill")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(T.accent)
                                    }
                                }
                                .frame(width: 14)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name)
                                        .font(.system(size: 13, weight: i == player.currentIndex ? .semibold : .regular))
                                        .foregroundColor(i == player.currentIndex ? T.accent : T.text)
                                        .lineLimit(1)
                                    Text(s.singer).font(.system(size: 11)).foregroundColor(T.dim).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().background(T.line).padding(.leading, 48)
                    }
                }
                .padding(.bottom, 20)
            }
        }
        .background(T.card)
    }
}