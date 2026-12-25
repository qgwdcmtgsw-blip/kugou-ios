import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit
import NukeUI

// MARK: - 歌词

/// 逐字歌词里的一个字（KRC），offset/duration 相对行起始，单位秒
struct LyricChar {
    var offset: Double
    var duration: Double
    var text: String
}

struct LyricLine: Identifiable {
    let id = UUID()
    var time: Double
    var text: String
    /// 字级时间；LRC 兜底时为 nil，按整行高亮
    var chars: [LyricChar]? = nil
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

/// KRC 逐字解析：行头 [行起始毫秒,行持续毫秒]，字块 <偏移毫秒,时长毫秒,0>字
func parseKrc(_ raw: String) -> [LyricLine] {
    var out: [LyricLine] = []
    let headTag = try? NSRegularExpression(pattern: #"^\[(\d+),(\d+)\]"#)
    let wordTag = try? NSRegularExpression(pattern: #"^\<(\d+),(\d+),\d*\>([^<]*)"#)
    for line in raw.components(separatedBy: .newlines) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let ns = trimmed as NSString
        guard let hm = headTag?.firstMatch(in: trimmed, range: NSRange(location: 0, length: ns.length)) else { continue }
        let st = (Double(ns.substring(with: hm.range(at: 1))) ?? 0) / 1000.0
        var rest = ns.substring(from: hm.range(at: 0).length)
        var chars: [LyricChar] = []
        var text = ""
        while rest.hasPrefix("<") {
            let rns = rest as NSString
            guard let wm = wordTag?.firstMatch(in: rest, range: NSRange(location: 0, length: rns.length)) else { break }
            let off = (Double(rns.substring(with: wm.range(at: 1))) ?? 0) / 1000.0
            let dur = (Double(rns.substring(with: wm.range(at: 2))) ?? 0) / 1000.0
            let wtext = rns.substring(with: wm.range(at: 3))
            if !wtext.isEmpty { chars.append(LyricChar(offset: off, duration: dur, text: wtext)) }
            text += wtext
            rest = rns.substring(from: wm.range(at: 0).length)
        }
        if text.isEmpty { continue }
        out.append(LyricLine(time: st, text: text, chars: chars))
    }
    return out.sorted { $0.time < $1.time }
}

func mmssToSec(_ tag: String) -> Double? {
    let parts = tag.split(separator: ":")
    guard parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) else { return nil }
    return m * 60 + s
}

// MARK: - 歌词显示设置（行距 / 字号 / 高亮色 / 对齐，存本地）

final class LyricStyle: ObservableObject {
    static let shared = LyricStyle()

    /// 可选高亮色
    static let palette: [(name: String, hex: UInt32)] = [
        ("黄", 0xFFE14D), ("青", 0x12C2A0), ("蓝", 0x4C9BFF),
        ("粉", 0xFF7BA8), ("紫", 0xB07BFF), ("白", 0xFFFFFF),
    ]

    @Published var lineSpacing: Double { didSet { d.set(lineSpacing, forKey: "lyricLineSpacing") } }
    @Published var fontSize: Double { didSet { d.set(fontSize, forKey: "lyricFontSize") } }
    @Published var colorIndex: Int { didSet { d.set(colorIndex, forKey: "lyricColorIndex") } }
    /// 0 左 1 中 2 右
    @Published var alignIndex: Int { didSet { d.set(alignIndex, forKey: "lyricAlignIndex") } }
    /// 是否开启 KRC 逐字点亮
    @Published var perChar: Bool { didSet { d.set(perChar, forKey: "lyricPerChar") } }

    private var d: UserDefaults { .standard }

    var highlight: Color {
        let i = min(max(colorIndex, 0), Self.palette.count - 1)
        return Color(hex: Self.palette[i].hex)
    }

    var textAlignment: TextAlignment {
        switch alignIndex {
        case 0: return .leading
        case 2: return .trailing
        default: return .center
        }
    }

    var frameAlign: Alignment {
        switch alignIndex {
        case 0: return .leading
        case 2: return .trailing
        default: return .center
        }
    }

    private init() {
        let u = UserDefaults.standard
        lineSpacing = u.object(forKey: "lyricLineSpacing") as? Double ?? 18
        fontSize = u.object(forKey: "lyricFontSize") as? Double ?? 17
        colorIndex = u.object(forKey: "lyricColorIndex") as? Int ?? 0
        alignIndex = u.object(forKey: "lyricAlignIndex") as? Int ?? 1
        perChar = (u.object(forKey: "lyricPerChar") as? Bool) ?? true
    }
}

final class Player: ObservableObject {
    static let shared = Player()

    @Published var current: Song?
    @Published var playing = false
    @Published var progress: Double = 0
    @Published var currentTime: Int = 0
    /// 精确到小数的播放秒数，用于 KRC 逐字点亮
    @Published var rawTime: Double = 0
    @Published var duration: Int = 0
    @Published var showFull = false
    @Published var loading = false
    @Published var lyric: [LyricLine] = []
    @Published var showQueue = false
    @Published var showComments = false
    @Published var showLyricSettings = false
    @Published var showRelated = false
    /// 队列是从哪儿播起来的（队列页里显示「来自：xxx」）
    @Published var sourceName = "播放队列"
    /// 0 顺序循环 1 单曲循环 2 随机
    @Published var repeatMode = 0
    /// 点「最近」时递增，队列页据此滚到当前行
    @Published var focusToken = 0
    /// 列表进入多选态时先把 mini 播放条藏起来，免得压住底部操作栏
    @Published var miniBarHidden = false

    // 队列和下标都要能被界面观察到（删歌 / 换曲后队列页要立刻刷新）
    @Published private var queue: [Song] = []
    @Published private var index = 0

    var queueSongs: [Song] { queue }
    var currentIndex: Int { index }
    private let av = AVPlayer()
    private var timer: Timer?
    private var endObserver: NSObjectProtocol?
    /// 换歌/切音质后预约的「就绪再定位」：不等整首下载，item 首帧就绪即补做 seek
    private var pendingSeek: Double?
    private var pendingSeekDeadline: Date?
    /// 封面缓存，锁屏信息每秒刷新时不用重复下载
    private var artCache: [String: UIImage] = [:]
    /// 上一次已经推给系统的歌词行，变了才刷新，省电也避开系统限流
    private var lastPushedLine = ""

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

    func play(_ songs: [Song], at: Int = 0, from: String = "播放队列") {
        guard !songs.isEmpty, at < songs.count else { return }
        queue = songs.map { Store.normalized($0) }
        index = at
        sourceName = from
        load()
    }

    /// 追加到队列末尾（队列空就直接开播）
    func enqueue(_ songs: [Song]) {
        guard !songs.isEmpty else { return }
        let add = songs.map { Store.normalized($0) }
        if queue.isEmpty {
            play(add, at: 0, from: "播放队列")
            return
        }
        queue.append(contentsOf: add)
    }

    /// 插到当前播放的下一首
    func playNext(_ songs: [Song]) {
        guard !songs.isEmpty else { return }
        let add = songs.map { Store.normalized($0) }
        if queue.isEmpty {
            play(add, at: 0, from: "播放队列")
            return
        }
        queue.insert(contentsOf: add, at: min(index + 1, queue.count))
    }

    private func load() {
        let song = queue[index]
        current = song
        Store.shared.addRecent(song)
        loading = true
        progress = 0
        currentTime = 0
        rawTime = 0
        pendingSeek = nil
        pendingSeekDeadline = nil
        duration = max(song.duration, 0)
        lyric = []
        // 已下载的歌优先读沙盒里缓存的歌词，飞行模式也有词
        if let local = DL.localLyric(song.hash) {
            lyric = local.isKrc ? parseKrc(local.text) : parseLrc(local.text)
        } else {
            Api.shared.lyric(hash: song.hash, mixSongId: song.mixSongId, albumAudioId: song.albumAudioId, name: song.name, singer: song.singer, duration: song.duration) { [weak self] text, isKrc in
                guard let self = self, self.current?.hash == song.hash else { return }
                self.lyric = isKrc ? parseKrc(text) : parseLrc(text)
                self.pushNow(force: true)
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
            self.pushNow(force: true)
        }
    }

    /// 本地文件直接播（已下载的歌，断网也能放）
    private func startFile(_ u: URL) {
        av.replaceCurrentItem(with: AVPlayerItem(url: u))
        av.play()
        playing = true
        startTimer()
        pushNow(force: true)
    }

    // MARK: 音质切换

    static let qualityOrder = ["auto", "128", "320", "flac"]
    static func qualityLabel(_ q: String) -> String {
        switch q {
        case "128": return "128K"
        case "320": return "320K"
        case "flac": return "无损"
        default: return "自动"
        }
    }

    /// 播放页胶囊：循环切换音质并按新音质重新拉流，尽量保留当前进度
    func cycleQuality() {
        let order = Self.qualityOrder
        let idx = order.firstIndex(of: Store.shared.quality) ?? 0
        Store.shared.quality = order[(idx + 1) % order.count]
        reloadCurrent(keepPosition: true)
    }

    /// 用当前歌曲重新拉流（切换音质等）；本地已下载文件不换源
    func reloadCurrent(keepPosition: Bool) {
        guard let song = current else { return }
        let pos = keepPosition ? rawTime : 0
        let filePath = song.localFile ?? DL.path(hash: song.hash)
        if FileManager.default.fileExists(atPath: filePath) { return }
        Api.shared.songUrl(hash: song.hash) { [weak self] url in
            guard let self = self, self.current?.hash == song.hash else { return }
            guard let s = url, let u = URL(string: s) else {
                self.playing = false
                return
            }
            self.av.replaceCurrentItem(with: AVPlayerItem(url: u))
            self.av.play()
            self.playing = true
            self.startTimer()
            // 不抢在 item 就绪前 seek：预约到首帧就绪后再补定位，避免 FLAC 起流慢时 seek 被丢弃
            self.schedulePendingSeek(pos)
            self.pushNow(force: true)
        }
    }

    /// 预约一次「就绪再定位」：pos 为 0 表示从头播，无需 seek；超时 3s 兜底直接定位
    private func schedulePendingSeek(_ target: Double) {
        guard target > 0 else {
            pendingSeek = nil
            pendingSeekDeadline = nil
            return
        }
        pendingSeek = target
        pendingSeekDeadline = Date().addingTimeInterval(3)
    }

    func toggle() {        if av.timeControlStatus == .playing {
            av.pause()
            playing = false
        } else {
            av.play()
            playing = true
            startTimer()
        }
        pushNow(force: true)
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        if auto && repeatMode == 1 {
            // 单曲循环：重头再放这首
            index = currentIndex
            load()
            return
        }
        if repeatMode == 2, queue.count > 1 {
            // 随机：避开当前这首
            var i = index
            while i == index { i = Int.random(in: 0..<queue.count) }
            index = i
        } else {
            index = (index + 1) % queue.count
        }
        load()
    }

    /// 顺序 → 单曲 → 随机 循环切换
    func cycleRepeat() { repeatMode = (repeatMode + 1) % 3 }

    /// 让队列页滚回正在播放的那行
    func revealCurrent() { focusToken &+= 1 }

    /// 从队列里删掉一首（删的是当前这首就顺势播下一位）
    func removeAt(_ i: Int) {
        guard i >= 0, i < queue.count else { return }
        let wasCurrent = i == index
        queue.remove(at: i)
        if queue.isEmpty {
            av.pause()
            playing = false
            current = nil
            index = 0
            return
        }
        if i < index {
            index -= 1
        } else if wasCurrent {
            index = min(index, queue.count - 1)
            load()
        } else if index >= queue.count {
            index = queue.count - 1
        }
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
        var total = item.duration.seconds
        if !total.isFinite || total <= 0 { total = Double(duration) }
        guard total > 0 else { return }
        let target = total * ratio
        performSeek(target: target, ratio: ratio)
    }

    /// 点击歌词行时跳转
    func seekTo(sec: Double) {
        guard let item = av.currentItem else { return }
        var total = item.duration.seconds
        if !total.isFinite || total <= 0 { total = Double(duration) }
        guard total > 0 else { return }
        let t = min(max(sec, 0), total)
        performSeek(target: t, ratio: t / total)
    }

    /// 统一跳转：先放开容差快速定位；歌词/进度不按目标值硬写，以播放器真实回读为准，偏差过大再细定位
    private func performSeek(target: Double, ratio: Double) {
        let tol = CMTime(seconds: 0.15, preferredTimescale: 600)
        av.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                toleranceBefore: tol, toleranceAfter: tol) { [weak self] finished in
            guard let self = self, finished else { return }
            DispatchQueue.main.async {
                // 进度条跟比例走；歌词/时间不硬写目标位置，等真实回读，避免 FLAC 定位缓冲期歌词先跑、声音后到
                self.progress = ratio
            }
            // 0.25s 后回读真实位置：FLAC 远程流帧索引不全，落点可能偏；偏差过大再零容差细定位
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self = self, self.av.currentItem != nil else { return }
                let now = self.av.currentTime().seconds
                guard now.isFinite else { return }
                if abs(now - target) > 0.35 {
                    self.av.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                                 toleranceBefore: .zero, toleranceAfter: .zero)
                }
                self.rawTime = now
                self.currentTime = Int(now)
            }
        }
    }

    private func startTimer() {
        timer?.invalidate()
        // 挂 common 模式：拖动 UIScrollView 时 RunLoop 切到跟踪模式，默认模式的 Timer 会被冻结
        // 0.1s 高频同步：逐字高亮平滑、seek 后歌词快速回位
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self, let item = self.av.currentItem else { return }
            // 就绪再定位：item 首帧就绪（或超时兜底）后补做跳转，避免起流慢时 seek 被丢弃
            if let pending = self.pendingSeek {
                let ready = item.status == .readyToPlay
                let timedOut = Date() > (self.pendingSeekDeadline ?? Date())
                if ready || timedOut {
                    let tol = CMTime(seconds: 0.15, preferredTimescale: 600)
                    self.av.seek(to: CMTime(seconds: pending, preferredTimescale: 600),
                                 toleranceBefore: tol, toleranceAfter: tol)
                    self.pendingSeek = nil
                    self.pendingSeekDeadline = nil
                }
            }
            let total = item.duration.seconds
            let now = self.av.currentTime().seconds
            guard total.isFinite, total > 0, now.isFinite else { return }
            self.progress = min(max(now / total, 0), 1)
            self.currentTime = Int(now)
            self.rawTime = now
            self.duration = Int(total)
            let isPlaying = self.av.timeControlStatus == .playing
            if isPlaying != self.playing {
                self.playing = isPlaying
                self.pushNow(force: true)
            } else {
                self.pushNow()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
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
        let line = lyricLine()
        let show = playing && !line.isEmpty
        var info: [String: Any] = [
            // 锁屏 / 控制中心同样把「标题位」让给歌词，播完一句就换一句
            MPMediaItemPropertyTitle: show ? line : s.name,
            MPMediaItemPropertyArtist: show ? "\(s.name) · \(s.singer)" : s.singer,
            MPMediaItemPropertyPlaybackDuration: Double(duration),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(currentTime),
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
        ]
        if let img = artCache[s.hash] {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
            return
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        loadArtwork(s) { [weak self] img in
            guard let self = self, let img = img, self.current?.hash == s.hash else { return }
            self.artCache[s.hash] = img
            self.updateNowPlaying()
        }
    }

    private func loadArtwork(_ s: Song, done: @escaping (UIImage?) -> Void) {
        if s.cover.hasPrefix("/") {
            done(UIImage(contentsOfFile: s.cover))
            return
        }
        let big = coverBig(s.cover, size: "500")
        guard big.hasPrefix("http"), let u = URL(string: big) else {
            done(nil)
            return
        }
        URLSession.shared.dataTask(with: u) { data, _, _ in
            let img = data.flatMap { UIImage(data: $0) }
            DispatchQueue.main.async { done(img) }
        }.resume()
    }

    // MARK: 实时歌词（锁屏原生播放器 / 灵动岛 / 桌面组件）

    /// 此刻应该显示的那一句，没有歌词返回空串
    func lyricLine() -> String {
        guard !lyric.isEmpty else { return "" }
        let t = Double(currentTime) + 0.15
        var hit = ""
        for l in lyric {
            if l.time <= t { hit = l.text } else { break }
        }
        return hit.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 歌词行 / 播放状态变了就刷一次系统锁屏 / 控制中心
    private func pushNow(force: Bool = false) {
        let line = lyricLine()
        if !force && line == lastPushedLine { return }
        lastPushedLine = line
        updateNowPlaying()
    }
}

// MARK: - 底部悬浮播放条

struct MiniBar: View {
    @ObservedObject var player = Player.shared

    /// 正在唱的那一句；没在播 / 没歌词就返回 nil（这时退回显示歌名）
    private var nowLine: String? {
        guard player.playing else { return nil }
        let t = player.lyricLine()
        return t.isEmpty ? nil : t
    }

    var body: some View {
        if let s = player.current {
            HStack(spacing: 10) {
                KCover(url: s.cover, size: 38, radius: 8)
                VStack(alignment: .leading, spacing: 1) {
                    // 歌名位：播放中显示实时歌词，暂停/没歌词显示歌名
                    Text(nowLine ?? s.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(T.text)
                        .lineLimit(1)
                        .truncationMode(.tail)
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

// MARK: - 播放页（封面大图打底，四屏左右滑动：封面 / 歌词 / 更多 / 数据）

struct PlayerView: View {
    @ObservedObject var player = Player.shared
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    /// 作为浮层从迷你条展开时由外部负责关闭；独立全屏展示时为空，退回 dismiss()
    var onClose: (() -> Void)? = nil
    @State private var page = 0

    // 封面图 & 从封面取到的上下配色（用于自动填色）
    @State private var art: UIImage?
    @State private var artSmall: UIImage?
    @State private var artKey: String = ""
    @State private var tintTop: Color = Color(hex: 0x2A3038)
    @State private var tintBottom: Color = Color(hex: 0x101216)

    /// 屏幕安全区（状态栏高度 / home 指示条高度）
    private var safeInsets: (top: CGFloat, bottom: CGFloat) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let win = scene?.windows.first { $0.isKeyWindow }
        let ins = win?.safeAreaInsets ?? UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
        return (ins.top, ins.bottom)
    }

    var body: some View {
        let w = UIScreen.main.bounds.width
        let h = UIScreen.main.bounds.height
        let ti = safeInsets.top
        let bi = safeInsets.bottom

        ZStack(alignment: .top) {
            // 背景铺满整屏（含状态栏与底部），单独成层，不参与内容布局
            backdrop
                .frame(width: w, height: h)

            VStack(spacing: 0) {
                topBar
                TabView(selection: $page) {
                    PlayerCoverPage(page: $page).tag(0)
                    PlayerLyricPage().tag(1)
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                PlayerBottomBar(page: $page)
            }
            .padding(.top, ti)
            .padding(.bottom, bi)
            .frame(width: w, height: h, alignment: .top)

            // 三个浮层面板：遮罩和面板各自 if 一条分支，
            // 这样淡入和上滑的过渡能分别播（整块 if 包起来只有根视图的过渡会生效）
            ZStack(alignment: .bottom) {
                if player.showQueue {
                    Color.black.opacity(0.45)
                        .transition(.opacity)
                        .onTapGesture { player.showQueue = false }
                }
                if player.showQueue {
                    QueuePanel(light: panelIsLight, onClose: { player.showQueue = false })
                        .frame(height: h * 0.68)
                        .clipShape(TopRoundedShape(radius: 20))
                        .padding(.bottom, 0)
                        .environment(\.colorScheme, panelIsLight ? .light : .dark)
                        .transition(.move(edge: .bottom))
                }
            }
            .allowsHitTesting(player.showQueue)

            ZStack(alignment: .bottom) {
                if player.showLyricSettings {
                    Color.black.opacity(0.35)
                        .transition(.opacity)
                        .onTapGesture { player.showLyricSettings = false }
                }
                if player.showLyricSettings {
                    LyricSettingsPanel()
                        .transition(.move(edge: .bottom))
                }
            }
            .frame(width: w, height: h, alignment: .bottom)
            .allowsHitTesting(player.showLyricSettings)

            ZStack(alignment: .bottom) {
                if player.showComments {
                    Color.black.opacity(0.45)
                        .transition(.opacity)
                        .onTapGesture { player.showComments = false }
                }
                if player.showComments {
                    // 左右和底部都铺到屏幕边，只有上面两个角是圆的；配色跟 App 主题走
                    CommentsView(target: .music(player.current?.albumAudioId ?? ""),
                                 onClose: { player.showComments = false },
                                 light: panelIsLight,
                                 bottomInset: max(bi - 8, 0))
                        .frame(height: h * 0.64)
                        .clipShape(TopRoundedShape(radius: 20))
                        .environment(\.colorScheme, panelIsLight ? .light : .dark)
                        .transition(.move(edge: .bottom))
                }
            }
            .allowsHitTesting(player.showComments)
        }
        .frame(width: w, height: h)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        // 面板进出：上滑 + 遮罩淡入，与播放页展开的弹性保持一致
        .animation(.spring(response: 0.38, dampingFraction: 0.88), value: player.showQueue)
        .animation(.spring(response: 0.38, dampingFraction: 0.88), value: player.showLyricSettings)
        .animation(.spring(response: 0.38, dampingFraction: 0.88), value: player.showComments)
        .fullScreenCover(isPresented: $player.showRelated) {
            PlayerRelatedView(art: art)
        }
        .onAppear { loadArt() }
        .onChange(of: player.current?.hash) { _ in loadArt() }
    }

    /// 播放页本身永远是深色（封面打底），但队列浮层要跟 App 主题走
    private var panelIsLight: Bool {
        switch store.theme {
        case "light": return true
        case "dark": return false
        default:
            let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            let win = scene?.windows.first { $0.isKeyWindow }
            return (win?.traitCollection.userInterfaceStyle ?? .light) != .dark
        }
    }

    // MARK: 封面加载 / 取色

    /// 载入当前封面，并算出模糊底图与上下配色
    private func loadArt() {
        guard let s = player.current else { return }
        guard s.hash != artKey else { return }
        artKey = s.hash
        let big = coverBig(s.cover, size: "1080")
        if s.cover.hasPrefix("/"), let img = UIImage(contentsOfFile: s.cover) {
            applyArt(img)
        } else if let u = URL(string: big), big.hasPrefix("http") {
            URLSession.shared.dataTask(with: u) { data, _, _ in
                guard let data = data, let img = UIImage(data: data) else { return }
                let small = Self.smallArt(img)
                let tint = Self.edgeTint(img)
                DispatchQueue.main.async {
                    self.art = img
                    self.artSmall = small
                    self.tintTop = tint.0
                    self.tintBottom = tint.1
                }
            }.resume()
        }
    }

    private func applyArt(_ img: UIImage) {
        art = img
        artSmall = Self.smallArt(img)
        let tint = Self.edgeTint(img)
        tintTop = tint.0
        tintBottom = tint.1
    }

    /// 压成 20×44 的小图：只保留原图纵向的色彩分布，铺开后绝认不出画面内容
    private static func smallArt(_ img: UIImage) -> UIImage {
        let size = CGSize(width: 20, height: 44)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// 取封面顶部 / 底部一行的平均色
    private static func edgeTint(_ img: UIImage) -> (Color, Color) {
        let fallback = (Color(hex: 0x2A3038), Color(hex: 0x101216))
        guard let cg = img.cgImage else { return fallback }
        var px = [UInt8](repeating: 0, count: 4 * 8)
        let result: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)? = px.withUnsafeMutableBytes { buf -> (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8)? in
            guard let base = buf.baseAddress,
                  let ctx = CGContext(data: base, width: 1, height: 8,
                                      bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 8))
            // CGContext 原点在左下：offset 0 是图片底部，offset 28 是图片顶部
            return (buf.load(fromByteOffset: 28, as: UInt8.self),
                    buf.load(fromByteOffset: 29, as: UInt8.self),
                    buf.load(fromByteOffset: 30, as: UInt8.self),
                    buf.load(fromByteOffset: 0, as: UInt8.self),
                    buf.load(fromByteOffset: 1, as: UInt8.self),
                    buf.load(fromByteOffset: 2, as: UInt8.self))
        }
        guard let r = result else { return fallback }
        // 整体压一档亮度，避免浅色封面（雨天、雪地这种）把四周衬得发白
        let k = 0.86
        return (Color(red: Double(r.0) / 255 * k, green: Double(r.1) / 255 * k, blue: Double(r.2) / 255 * k),
                Color(red: Double(r.3) / 255 * k, green: Double(r.4) / 255 * k, blue: Double(r.5) / 255 * k))
    }

    /// 背景：封面按宽度完整显示并整体下移，上下用同一张图的极糊色块延伸、羽化融入；
    /// 歌词页只留这层糊色，画面内容完全认不出
    private var backdrop: some View {
        ZStack(alignment: .top) {
            // 1) 自动填色：从封面顶部 / 底部取出的颜色做纵向渐变，兜底用
            LinearGradient(colors: [tintTop, Self.midTone(tintTop, tintBottom), tintBottom],
                           startPoint: .top, endPoint: .bottom)

            // 2) 延展层：20×44 的小图铺满 + 模糊，只保留原图纵向色彩分布，看不到画面内容
            //    放大 1.3 倍是为了让模糊产生的透明边跑到屏幕外，否则四周会透出底色发白
            //    封面页只压 4%，让顶部延展色和封面天空亮度接近，接缝才不突兀
            if let small = artSmall {
                Image(uiImage: small)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: page == 0 ? 36 : 24)
                    .overlay(Color.black.opacity(page == 0 ? 0.04 : 0.26))
                    .scaleEffect(1.3)
            }

            // 3) 封面页：主图等比完整显示、下移 88pt、上下长羽化融进延展层
            if page == 0, let ui = art {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFit()
                    .mask(
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .white, location: 0.18),
                            .init(color: .white, location: 0.88),
                            .init(color: .clear, location: 1)
                        ], startPoint: .top, endPoint: .bottom)
                    )
                    .padding(.top, 88)
            }

            // 4) 上下压暗，保证状态栏 / 歌词 / 控制区文字可读；
            //    顶部只在状态栏那一小段压，迅速回落到 0，避免在封面顶边形成一条暗带
            LinearGradient(stops: [
                .init(color: Color.black.opacity(0.30), location: 0),
                .init(color: Color.black.opacity(0.06), location: 0.12),
                .init(color: Color.black.opacity(0.02), location: 0.32),
                .init(color: Color.black.opacity(0.18), location: 0.56),
                .init(color: Color.black.opacity(0.66), location: 0.84),
                .init(color: Color.black.opacity(0.88), location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
        .clipped()
        // 封面页 ↔ 歌词页切换时，模糊半径和压暗层平滑过渡，不再硬跳
        .animation(.easeInOut(duration: 0.4), value: page)
    }

    private static func midTone(_ a: Color, _ b: Color) -> Color {
        let ui1 = UIColor(a), ui2 = UIColor(b)
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        ui1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        ui2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(red: Double((r1 + r2) / 2), green: Double((g1 + g2) / 2), blue: Double((b1 + b2) / 2))
    }

    private var topBar: some View {
        ZStack {
            HStack(spacing: 6) {
                ForEach(0..<2, id: \.self) { i in
                    Circle()
                        .fill(page == i ? Color.white : Color.white.opacity(0.40))
                        .frame(width: page == i ? 7 : 5, height: page == i ? 7 : 5)
                }
            }

            HStack {
                Button {
                    // 浮层里没有 presentation 可 dismiss，交给外部收起
                    if let onClose { onClose() } else { dismiss() }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                HStack(spacing: 20) {
                    Button { player.showQueue = true } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .buttonStyle(.plain)

                    Button { player.showComments = true } label: {
                        Image(systemName: "bubble.left")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    .buttonStyle(.plain)

                    Menu {
                        if let s = player.current {
                            Button { player.showRelated = true } label: {
                                Label("歌曲相关", systemImage: "info.circle")
                            }
                            Button { DL.shared.download(s) } label: {
                                Label("下载", systemImage: "arrow.down.circle")
                            }
                            Button { player.playNext([s]) } label: {
                                Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
                            }
                            Button { UIPasteboard.general.string = "\(s.name) - \(s.singer)" } label: {
                                Label("复制歌名", systemImage: "doc.on.doc")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                            .rotationEffect(.degrees(90))
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 4)
    }

}

// MARK: - 底部控制区（所有屏共用：图标行 → 进度条 → 播放键，酷狗的顺序）

struct PlayerBottomBar: View {
    @ObservedObject var player = Player.shared
    @EnvironmentObject var store: Store
    @Binding var page: Int

    @State private var scrubbing = false
    @State private var draft: Double = 0

    private var liked: Bool {
        guard let s = player.current else { return false }
        return store.favHashes.contains(s.hash)
    }

    private var shownTime: Int {
        scrubbing ? Int(draft * Double(max(player.duration, 1))) : player.currentTime
    }

    var body: some View {
        VStack(spacing: 14) {
            iconRow
            progressRow
            controlRow
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    // MARK: 一排按钮（进度条上面）

    private var iconRow: some View {
        HStack {
            // 原来这里是「词」按钮，现在改成歌词设置入口（Aa）
            Button { player.showLyricSettings = true } label: {
                Text("Aa")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white.opacity(0.88))
                    .frame(maxWidth: .infinity)
                    .frame(height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            iconButton("arrow.down.circle", nil) {
                if let s = player.current { DL.shared.download(s) }
            }
            iconButton(liked ? "heart.fill" : "heart", nil, on: liked) {
                if let s = player.current { store.toggleFav(s.hash) }
            }
            iconButton("bubble.left", nil) { player.showComments = true }

            Menu {
                if let s = player.current {
                    Button { player.playNext([s]) } label: {
                        Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
                    }
                    Button { player.enqueue([s]) } label: {
                        Label("加到队列", systemImage: "text.badge.plus")
                    }
                    Button { UIPasteboard.general.string = "\(s.name) - \(s.singer)" } label: {
                        Label("复制歌名", systemImage: "doc.on.doc")
                    }
                    Button { player.showRelated = true } label: {
                        Label("歌曲相关", systemImage: "info.circle")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18))
                    .foregroundColor(.white.opacity(0.88))
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
        }
    }

    private func iconButton(_ icon: String, _ text: String?,
                            on: Bool = false,
                            _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(on ? T.accent : Color.white.opacity(0.88))
                if let text = text {
                    Text(text).font(.system(size: 9)).foregroundColor(Color.white.opacity(0.55))
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: 进度条

    private var progressRow: some View {
        VStack(spacing: 2) {
            // 自绘细杆：平时 2.5pt 且不显示拇指（贴近 Apple Music），按住拖动才浮出拇指
            GeometryReader { geo in
                let wd = max(geo.size.width, 1)
                let ratio = CGFloat(min(max(scrubbing ? draft : player.progress, 0), 1))
                let knob: CGFloat = scrubbing ? 15 : 0
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                        .frame(height: 2.5)
                    Capsule()
                        .fill(Color.white.opacity(0.95))
                        .frame(width: wd * ratio, height: 2.5)
                    if knob > 0 {
                        Circle()
                            .fill(Color.white)
                            .frame(width: knob, height: knob)
                            .shadow(color: Color.black.opacity(0.28), radius: 3, x: 0, y: 1)
                            .offset(x: min(max(wd * ratio - knob / 2, 0), wd - knob))
                    }
                }
                .frame(height: 26)
                .animation(.easeOut(duration: 0.16), value: scrubbing)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            let r = min(max(Double(g.location.x / wd), 0), 1)
                            if !scrubbing {
                                scrubbing = true
                                // 按住进度条给一次轻触感，和系统播放器的手感对齐
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            draft = r
                            // 拖动中只更新草稿进度，不连续发 seek，避免互相打断
                        }
                        .onEnded { _ in
                            scrubbing = false
                            player.seek(to: draft)
                        }
                )
            }
            .frame(height: 26)

            HStack {
                Text(mmss(shownTime))
                Spacer()
                Text(mmss(player.duration))
            }
            .font(.system(size: 11).monospacedDigit())
            .foregroundColor(.white.opacity(0.60))
        }
    }

    // MARK: 播放键一排

    private var controlRow: some View {
        HStack {
            Button { player.cycleRepeat() } label: {
                Image(systemName: repeatIcon)
                    .font(.system(size: 17))
                    .foregroundColor(player.repeatMode == 0 ? Color.white.opacity(0.55) : T.accent)
                    .frame(width: 46, height: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button { player.prev() } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.white)
                    .frame(width: 60, height: 60)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { player.toggle() } label: {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.18))
                        .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.8))
                        .frame(width: 68, height: 68)
                    Image(systemName: player.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundColor(.white)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 22)

            Button { player.next() } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.white)
                    .frame(width: 60, height: 60)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Button { player.showQueue = true } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(Color.white.opacity(0.55))
                    .frame(width: 46, height: 46)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var repeatIcon: String {
        switch player.repeatMode {
        case 1: return "repeat.1"
        case 2: return "shuffle"
        default: return "repeat"
        }
    }
}

// MARK: - 第一屏：封面（背景就是这张封面，中间压两行歌词，底部歌曲信息）

struct PlayerCoverPage: View {
    @ObservedObject var player = Player.shared
    @ObservedObject var store = Store.shared
    @Binding var page: Int

    private var cur: Int {
        player.lyric.lastIndex { $0.time <= Double(player.currentTime) } ?? -1
    }

    private var preview: [String] {
        guard !player.lyric.isEmpty else { return [] }
        let i = min(max(cur, 0), player.lyric.count - 1)
        var out = [player.lyric[i].text]
        if i + 1 < player.lyric.count { out.append(player.lyric[i + 1].text) }
        return out.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            VStack(spacing: 14) {
                if preview.isEmpty {
                    Text(player.current == nil ? "还没在放歌" : "纯音乐，请欣赏")
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.55))
                } else {
                    Text(preview[0])
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Color(hex: 0xFFE14D))
                        .multilineTextAlignment(.center)
                    if preview.count > 1 {
                        Text(preview[1])
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.55))
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .padding(.horizontal, 34)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { page = 1 }

            Color.clear.frame(height: 34)

            if let s = player.current {
                VStack(spacing: 9) {
                    Text(s.name)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 7) {
                        Text(s.singer)
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.72))
                            .lineLimit(1)
                        PlayerChip(text: "关注")
                        Button { player.cycleQuality() } label: {
                            PlayerChip(text: Player.qualityLabel(store.quality))
                        }
                        .buttonStyle(.plain)
                        PlayerChip(text: "3D丽音")
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 14)
                .contentShape(Rectangle())
                .onTapGesture { player.showRelated = true }
            }
        }
    }
}

/// 播放页里的小胶囊标签
struct PlayerChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundColor(.white.opacity(0.78))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .overlay(Capsule().stroke(Color.white.opacity(0.26), lineWidth: 0.8))
    }
}

// MARK: - 第二屏：全屏歌词（纯 UIKit UIScrollView，delegate 可靠识别滚动活动）

struct PlayerLyricPage: View {
    @ObservedObject var player = Player.shared
    @ObservedObject var store = Store.shared
    @ObservedObject var style = LyricStyle.shared

    private var cur: Int {
        player.lyric.lastIndex { $0.time <= player.rawTime } ?? -1
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            if player.lyric.isEmpty {
                Spacer()
                Hint(text: player.current == nil ? "还没在放歌" : "这首歌暂时没有歌词")
                Spacer()
            } else {
                LyricScrollUIKit(
                    lines: player.lyric,
                    cur: cur,
                    time: player.rawTime,
                    style: style,
                    onPick: { idx in
                        guard idx >= 0, idx < player.lyric.count else { return }
                        player.seekTo(sec: player.lyric[idx].time)
                    }
                )
            }
        }
    }

    private var header: some View {
        VStack(spacing: 7) {
            Text(player.current?.name ?? "青岑音乐")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            HStack(spacing: 7) {
                Text(player.current?.singer ?? "")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.70))
                    .lineLimit(1)
                PlayerChip(text: "关注")
                Button { player.cycleQuality() } label: {
                    PlayerChip(text: Player.qualityLabel(store.quality))
                }
                .buttonStyle(.plain)
                PlayerChip(text: "3D丽音")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

/// 纯 UIKit 歌词滚动：UIScrollView + 手动构建行视图，不嵌套 UIHostingController
private struct LyricScrollUIKit: UIViewRepresentable {
    let lines: [LyricLine]
    let cur: Int
    /// 当前播放秒数，用于 KRC 逐字点亮
    let time: Double
    let style: LyricStyle
    let onPick: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIView(context: Context) -> UIScrollView {
        let sv = UIScrollView()
        sv.delegate = context.coordinator
        sv.showsVerticalScrollIndicator = false
        sv.alwaysBounceVertical = true
        sv.contentInsetAdjustmentBehavior = .never
        sv.backgroundColor = .clear
        let c = context.coordinator
        c.scrollView = sv
        c.lines = lines
        c.cur = cur
        c.time = time
        c.rebuildRows(style: style)
        c.follow(cur, animated: false)
        return sv
    }

    func updateUIView(_ sv: UIScrollView, context: Context) {
        let c = context.coordinator
        c.onPick = onPick
        let linesChanged = c.lines.count != lines.count
        c.lines = lines
        c.cur = cur
        c.time = time
        if linesChanged {
            c.rebuildRows(style: style)
            c.followCur = -1
        }
        c.layout(style: style)
        c.refreshRows(style: style)
        // 非浏览态才跟随进度条；且只在当前行索引变化时滚动
        if !c.paused, cur >= 0, cur < lines.count, cur != c.followCur {
            c.followCur = cur
            c.follow(cur, animated: true)
        }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var scrollView: UIScrollView?
        var lines: [LyricLine] = []
        var cur: Int = -1
        var time: Double = 0
        var onPick: (Int) -> Void = { _ in }

        /// 浏览/暂停跟随态：手动浏览期间关闭跟进度条自动滚动
        var paused = false
        /// 手指拖动或惯性减速中
        var dragging = false
        var centerIdx = 0
        var followCur = -1
        var idleWork: DispatchWorkItem?

        var rowViews: [UIView] = []
        var mainLabels: [UILabel] = []
        /// 高亮色叠层（KTV 双色扫光），盖在暗色主标签之上
        var hiLabels: [UILabel] = []
        var timeLabels: [UILabel] = []
        var playButtons: [UIButton] = []
        var bgViews: [UIView] = []
        /// 每行真实高度 / 起始偏移（累计），长句换行也不漂移
        var rowHeights: [CGFloat] = []
        var rowOffsets: [CGFloat] = []

        var style: LyricStyle

        /// 上下各留半屏占位，保证第一行/最后一行也能停在屏幕中线进入预览态
        private var pad: CGFloat { (scrollView?.bounds.height ?? 300) / 2 }
        private var spacing: CGFloat { CGFloat(style.lineSpacing) }

        init(onPick: @escaping (Int) -> Void) {
            self.onPick = onPick
            self.style = LyricStyle.shared
        }

        // MARK: 行视图构建
        func rebuildRows(style: LyricStyle) {
            self.style = style
            rowViews.forEach { $0.removeFromSuperview() }
            rowViews.removeAll(); mainLabels.removeAll(); hiLabels.removeAll(); timeLabels.removeAll()
            playButtons.removeAll(); bgViews.removeAll()
            rowHeights.removeAll(); rowOffsets.removeAll()
            guard let sv = scrollView else { return }
            for i in 0..<lines.count {
                let row = UIView()
                row.tag = i

                let bg = UIView()
                bg.layer.cornerRadius = 8
                bg.backgroundColor = .clear
                row.addSubview(bg)

                let time = UILabel()
                time.font = .systemFont(ofSize: 10)
                time.textColor = UIColor.white.withAlphaComponent(0.6)
                time.isHidden = true
                row.addSubview(time)

                let lab = UILabel()
                lab.numberOfLines = 0
                lab.lineBreakMode = .byWordWrapping
                row.addSubview(lab)

                let hiLab = UILabel()
                hiLab.numberOfLines = 0
                hiLab.lineBreakMode = .byWordWrapping
                hiLab.isHidden = true
                row.addSubview(hiLab)

                let btn = UIButton(type: .system)
                btn.tag = i
                btn.setImage(UIImage(systemName: "play.fill"), for: .normal)
                btn.titleLabel?.font = .systemFont(ofSize: 11, weight: .semibold)
                btn.tintColor = UIColor.white.withAlphaComponent(0.85)
                btn.addTarget(self, action: #selector(playTapped(_:)), for: .touchUpInside)
                btn.isHidden = true
                row.addSubview(btn)

                let tap = UITapGestureRecognizer(target: self, action: #selector(rowTapped(_:)))
                row.addGestureRecognizer(tap)

                sv.addSubview(row)
                rowViews.append(row); bgViews.append(bg); timeLabels.append(time)
                mainLabels.append(lab); hiLabels.append(hiLab); playButtons.append(btn)
            }
            layout(style: style)
            refreshRows(style: style)
        }

        /// 用 UILabel 实测折行高度：单行就是单行高，只有超长句才折行
        private func measureHeight(_ text: String, width: CGFloat) -> CGFloat {
            let font = UIFont.systemFont(ofSize: CGFloat(style.fontSize), weight: .regular)
            let lab = UILabel()
            lab.font = font
            lab.numberOfLines = 0
            lab.lineBreakMode = .byWordWrapping
            lab.text = text
            let size = lab.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            return max(ceil(size.height), 24)
        }

        func layout(style: LyricStyle) {
            self.style = style
            guard let sv = scrollView, !rowViews.isEmpty else { return }
            let width = sv.bounds.width
            let baseSide: CGFloat = 26
            let markSide: CGFloat = 5
            let labelWidth = width - baseSide * 2
            rowHeights = lines.map { measureHeight($0.text, width: labelWidth) }
            var y = pad
            rowOffsets = []
            for i in 0..<lines.count {
                rowOffsets.append(y)
                rowViews[i].frame = CGRect(x: 0, y: y, width: width, height: rowHeights[i])
                y += rowHeights[i] + spacing
            }
            let contentH = pad * 2 + rowHeights.reduce(0, +) + spacing * CGFloat(max(0, lines.count - 1))
            sv.contentSize = CGSize(width: width, height: contentH)
            for i in rowViews.indices {
                let row = rowViews[i]
                let h = rowHeights[i]
                let mark = paused && i == centerIdx
                let side: CGFloat = mark ? markSide : baseSide
                bgViews[i].frame = CGRect(x: side, y: 0, width: row.bounds.width - side * 2, height: h)
                var x = side
                let timeW: CGFloat = 34
                if mark {
                    timeLabels[i].frame = CGRect(x: x, y: 0, width: timeW, height: h)
                    x += timeW + 8
                }
                let btnW: CGFloat = 28
                playButtons[i].frame = CGRect(x: row.bounds.width - side - btnW, y: 0, width: btnW, height: h)
                let labRight = mark ? side + btnW + 8 : side
                let labW = row.bounds.width - x - labRight
                mainLabels[i].frame = CGRect(x: x, y: 0, width: max(0, labW), height: h)
                hiLabels[i].frame = mainLabels[i].frame
            }
        }

        func refreshRows(style: LyricStyle) {
            self.style = style
            let idx = min(max(style.colorIndex, 0), LyricStyle.palette.count - 1)
            let hi = UIColor(hex: LyricStyle.palette[idx].hex)
            let dim = UIColor.white.withAlphaComponent(0.55)
            let baseSize = CGFloat(style.fontSize)
            for i in rowViews.indices {
                let line = lines[i]
                let active = paused ? i == centerIdx : i == cur
                let mark = paused && i == centerIdx
                let lab = mainLabels[i]
                let hiLab = hiLabels[i]
                let size = active ? baseSize : baseSize - 2
                let weight: UIFont.Weight = active ? .semibold : .regular
                let font = UIFont.systemFont(ofSize: size, weight: weight)
                let rowH = rowViews[i].bounds.height

                if active, !paused, style.perChar, let chars = line.chars, !chars.isEmpty {
                    // KTV 双色扫光：下层暗色全字，上层高亮色按进度横向裁剪露出，单字可亮一半
                    let widths = chars.map { ($0.text as NSString).size(withAttributes: [.font: font]).width }
                    let totalW = widths.reduce(0, +)
                    var cutX: CGFloat = 0
                    for (ch, w) in zip(chars, widths) {
                        let start = line.time + ch.offset
                        let end = start + ch.duration
                        if time >= end { cutX += w }
                        else if time > start {
                            cutX += w * (ch.duration > 0 ? CGFloat((time - start) / ch.duration) : 1)
                        } else { break }
                    }
                    let boxX = lab.frame.minX
                    let boxW = lab.frame.width
                    var textX = boxX
                    switch style.alignIndex {
                    case 0: textX = boxX
                    case 2: textX = boxX + max(0, boxW - totalW)
                    default: textX = boxX + max(0, (boxW - totalW) / 2)
                    }
                    let th = max(ceil((line.text as NSString).size(withAttributes: [.font: font]).height), 24)
                    let rect = CGRect(x: textX, y: max(0, (rowH - th) / 2), width: totalW, height: th)
                    lab.frame = rect; hiLab.frame = rect
                    lab.attributedText = nil; hiLab.attributedText = nil
                    lab.font = font; hiLab.font = font
                    lab.textAlignment = .left; hiLab.textAlignment = .left
                    lab.textColor = dim; hiLab.textColor = hi
                    lab.text = line.text; hiLab.text = line.text
                    if cutX <= 0 {
                        hiLab.isHidden = true; hiLab.layer.mask = nil
                    } else {
                        hiLab.isHidden = false
                        let mask = CALayer()
                        mask.frame = CGRect(x: 0, y: 0, width: min(cutX, totalW), height: th)
                        mask.backgroundColor = UIColor.white.cgColor
                        hiLab.layer.mask = mask
                    }
                } else {
                    hiLab.isHidden = true; hiLab.layer.mask = nil
                    lab.attributedText = nil
                    lab.font = font
                    lab.textColor = active ? hi : dim
                    lab.text = line.text
                    switch style.alignIndex {
                    case 0: lab.textAlignment = .left
                    case 2: lab.textAlignment = .right
                    default: lab.textAlignment = .center
                    }
                    if paused { lab.textAlignment = .center }
                    let th = lab.sizeThatFits(CGSize(width: lab.frame.width, height: CGFloat.greatestFiniteMagnitude)).height
                    lab.frame = CGRect(x: lab.frame.minX, y: max(0, (rowH - th) / 2),
                                       width: lab.frame.width, height: max(th, rowH))
                }
                if mark {
                    let tlab = timeLabels[i]
                    let tsize = tlab.sizeThatFits(CGSize(width: 34, height: CGFloat.greatestFiniteMagnitude))
                    tlab.frame = CGRect(x: tlab.frame.minX, y: max(0, (rowH - tsize.height) / 2),
                                         width: tlab.frame.width, height: tsize.height)
                    let btn = playButtons[i]
                    btn.sizeToFit()
                    let bsize = btn.frame.size
                    btn.frame = CGRect(x: btn.frame.minX, y: max(0, (rowH - bsize.height) / 2),
                                        width: bsize.width, height: bsize.height)
                }
                timeLabels[i].isHidden = !mark
                playButtons[i].isHidden = !mark
                timeLabels[i].text = mmss(Int(line.time))
                bgViews[i].backgroundColor = mark ? UIColor.white.withAlphaComponent(0.14) : .clear
            }
        }

        // MARK: 滚动定位
        private func contentHeight() -> CGFloat {
            pad * 2 + rowHeights.reduce(0, +) + spacing * CGFloat(max(0, lines.count - 1))
        }

        func follow(_ idx: Int, animated: Bool) {
            guard let sv = scrollView, idx >= 0, idx < lines.count, idx < rowOffsets.count else { return }
            let rowCenter = rowOffsets[idx] + rowHeights[idx] / 2
            let maxY = max(0, contentHeight() - sv.bounds.height)
            let y = min(max(0, rowCenter - sv.bounds.height / 2), maxY)
            sv.setContentOffset(CGPoint(x: 0, y: y), animated: animated)
        }

        /// 遍历行视图，取中心点离屏幕中线最近的一行
        private func nearestIndex(of sv: UIScrollView) -> Int {
            guard !rowViews.isEmpty else { return 0 }
            let centerY = sv.contentOffset.y + sv.bounds.height / 2
            var best = 0
            var bestDist = CGFloat.greatestFiniteMagnitude
            for i in rowViews.indices {
                let c = rowOffsets[i] + rowHeights[i] / 2
                let d = abs(c - centerY)
                if d < bestDist { bestDist = d; best = i }
            }
            return best
        }

        // MARK: UIScrollViewDelegate
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            dragging = true
            paused = true
            idleWork?.cancel()
            centerIdx = nearestIndex(of: scrollView)
            layout(style: style)
            refreshRows(style: style)
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard dragging else { return }
            centerIdx = nearestIndex(of: scrollView)
            idleWork?.cancel()   // 滚动活动持续，刷新空闲计时
            layout(style: style)
            refreshRows(style: style)
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate {
                dragging = false
                startIdle()
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            dragging = false
            startIdle()
        }

        /// 连续 5 秒无滚动活动后退出浏览态、恢复跟随
        private func startIdle() {
            idleWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.paused = false
                self.dragging = false
                self.followCur = -1
                self.layout(style: self.style)
                self.refreshRows(style: self.style)
                self.follow(self.cur, animated: true)
            }
            idleWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
        }

        // MARK: 点选
        @objc private func rowTapped(_ g: UITapGestureRecognizer) {
            guard let row = g.view, paused, row.tag == centerIdx else { return }
            pick(row.tag)
        }

        @objc private func playTapped(_ b: UIButton) {
            pick(b.tag)
        }

        private func pick(_ i: Int) {
            idleWork?.cancel()
            onPick(i)
            paused = false
            dragging = false
            followCur = -1
            layout(style: style)
            refreshRows(style: style)
        }
    }
}

// MARK: - 歌词设置面板（底部半屏，改完立即生效）

struct LyricSettingsPanel: View {
    @ObservedObject var style = LyricStyle.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("歌词设置")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button { Player.shared.showLyricSettings = false } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.72))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.10), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 10)

            preview

            sliderRow("字号", value: $style.fontSize, range: 13...24)
            sliderRow("行距", value: $style.lineSpacing, range: 4...34)

            colorRow
            alignRow
            perCharRow
        }
        .padding(.bottom, 24)
        .background(Color(hex: 0x16191F),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }

    private var preview: some View {
        VStack(spacing: CGFloat(style.lineSpacing) * 0.5) {
            Text("思念的海啸 把我困在孤岛")
                .font(.system(size: CGFloat(style.fontSize), weight: .semibold))
                .foregroundColor(style.highlight)
            Text("漂流瓶写着 你别走好不好")
                .font(.system(size: max(CGFloat(style.fontSize) - 2, 11)))
                .foregroundColor(.white.opacity(0.55))
        }
        .multilineTextAlignment(style.textAlignment)
        .frame(maxWidth: .infinity, alignment: style.frameAlign)
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(Color.white.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }

    private func sliderRow(_ title: String, value: Binding<Double>,
                           range: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.70))
                .frame(width: 34, alignment: .leading)
            Slider(value: value, in: range, step: 1)
                .tint(T.accent)
            Text("\(Int(value.wrappedValue))")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.78))
                .frame(width: 30, alignment: .trailing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 2)
    }

    private var colorRow: some View {
        HStack(spacing: 12) {
            Text("高亮")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.70))
                .frame(width: 34, alignment: .leading)
            ForEach(LyricStyle.palette.indices, id: \.self) { i in
                Button { style.colorIndex = i } label: {
                    Circle()
                        .fill(Color(hex: LyricStyle.palette[i].hex))
                        .frame(width: 26, height: 26)
                        .overlay(
                            Circle().stroke(Color.white.opacity(style.colorIndex == i ? 0.95 : 0),
                                            lineWidth: 2)
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private var alignRow: some View {
        let titles = ["左对齐", "居中", "右对齐"]
        return HStack(spacing: 10) {
            Text("对齐")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.70))
                .frame(width: 34, alignment: .leading)
            ForEach(0..<titles.count, id: \.self) { i in
                Button { style.alignIndex = i } label: {
                    Text(titles[i])
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(style.alignIndex == i
                                         ? Color(hex: 0x0E1013) : .white.opacity(0.80))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(style.alignIndex == i ? T.accent : Color.white.opacity(0.10),
                                    in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
    }

    private var perCharRow: some View {
        HStack(spacing: 10) {
            Text("逐字歌词")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.70))
                .frame(width: 52, alignment: .leading)
            Toggle("", isOn: $style.perChar)
                .tint(T.accent)
                .labelsHidden()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.top, 6)
    }
}

// MARK: - 歌曲相关（独立全屏页，与 0.4.22 一致）

struct PlayerRelatedView: View {
    @ObservedObject var player = Player.shared
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    /// 播放页算好的封面，拿来当这页的模糊底
    var art: UIImage?

    @State private var mvTarget: MvItem?
    @State private var album: Album?
    @State private var rank: SongRank?
    @State private var versions: [Song] = []
    @State private var similar: [Song] = []
    @State private var mvs: [MvItem] = []
    @State private var loadedHash = ""
    @State private var introOpen = false

    private var insets: (top: CGFloat, bottom: CGFloat) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let win = scene?.windows.first { $0.isKeyWindow }
        let ins = win?.safeAreaInsets ?? UIEdgeInsets(top: 47, left: 0, bottom: 34, right: 0)
        return (ins.top, ins.bottom)
    }

    var body: some View {
        let w = UIScreen.main.bounds.width
        let h = UIScreen.main.bounds.height
        let ti = insets.top
        let bi = insets.bottom

        ZStack(alignment: .top) {
            background
                .frame(width: w, height: h)

            VStack(spacing: 0) {
                topBar

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        if let s = player.current {
                            infoCard(s)
                            if let r = rank, !r.rows.isEmpty { rankCard(r) }
                            if !similarSongs.isEmpty {
                                songCard("相似歌曲", similarSongs.count, similarSongs)
                            }
                            if !versions.isEmpty {
                                songCard("更多版本", versions.count, versions)
                            }
                            if !mvs.isEmpty { mvCard }
                            AudioParamCard()
                        } else {
                            Text("还没在放歌")
                                .font(.system(size: 13))
                                .foregroundColor(.white.opacity(0.5))
                                .padding(.top, 60)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, bi + 20)
                }
            }
            .padding(.top, ti)
            .frame(width: w, height: h, alignment: .top)
        }
        .frame(width: w, height: h)
        .ignoresSafeArea()
        .background(Color(hex: 0x0C0E12))
        .preferredColorScheme(.dark)
        .fullScreenCover(item: $mvTarget) { mv in
            MvView(mv: mv)
        }
        .onAppear { load() }
        .onChange(of: player.current?.hash) { _ in load() }
    }

    /// 封面糊底 + 深色罩，跟播放页同一套色系
    private var background: some View {
        ZStack {
            Color(hex: 0x0C0E12)
            if let ui = art {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 45)
                    .overlay(Color(hex: 0x0C0E12).opacity(0.74))
            } else {
                LinearGradient(colors: [Color(hex: 0x1C2530), Color(hex: 0x120F14)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .clipped()
    }

    private var topBar: some View {
        ZStack {
            Text("歌曲相关")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)

            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 4)
    }

    /// 相似歌曲要剔掉已经在「更多版本」里的同名版本
    private var similarSongs: [Song] {
        var seen = Set<String>()
        return similar.filter { s in
            if versions.contains(where: { $0.hash == s.hash }) { return false }
            if seen.contains(s.name) { return false }
            seen.insert(s.name)
            return true
        }
    }

    // MARK: 歌曲信息卡

    private func infoCard(_ s: Song) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.name)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)

            if let date = album?.date, !date.isEmpty {
                Text("\(date) 发行")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.top, 6)
            }

            VStack(spacing: 12) {
                linkRow(cover: album?.cover ?? s.cover, round: true, key: "歌手", value: s.singer)
                linkRow(cover: album?.cover ?? s.cover, round: false, key: "专辑", value: s.album)
            }
            .padding(.top, 14)

            if let intro = album?.intro, !intro.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text("专辑介绍")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.45))
                    Text(intro)
                        .font(.system(size: 12.5))
                        .foregroundColor(.white.opacity(0.72))
                        .lineSpacing(4)
                        .lineLimit(introOpen ? nil : 3)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { introOpen.toggle() }
                    } label: {
                        HStack(spacing: 2) {
                            Text(introOpen ? "收起" : "展开")
                            Image(systemName: introOpen ? "chevron.up" : "chevron.down")
                        }
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.42))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 14)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func linkRow(cover: String, round: Bool, key: String, value: String) -> some View {
        HStack(spacing: 10) {
            KCover(url: cover, size: 34, radius: round ? 17 : 7)
            Text("\(key)：")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.45))
            Text(value.isEmpty ? "未知" : value)
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.90))
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.26))
        }
    }

    // MARK: 全球上榜记录（时间线）

    private func rankCard(_ r: SongRank) -> some View {
        let rows = Array(r.rows.prefix(8))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("全球上榜记录")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Text("\(r.platformNum > 0 ? r.platformNum : rows.count)")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.42))
                Spacer(minLength: 0)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 2) {
                        Circle()
                            .stroke(Color.white.opacity(0.85), lineWidth: 1.6)
                            .frame(width: 8, height: 8)
                            .padding(.top, 5)
                        if i < rows.count - 1 {
                            Rectangle()
                                .fill(Color.white.opacity(0.14))
                                .frame(width: 1)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(width: 9)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.date)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                        Text(row.rank > 0 ? "\(row.platform) 第\(row.rank)名" : row.platform)
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.58))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: 相似歌曲 / 更多版本

    private func songCard(_ title: String, _ count: Int, _ songs: [Song]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 15))
                    .foregroundColor(.white.opacity(0.32))
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Text("\(count)")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.42))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.24))
            }
            .padding(.bottom, 10)

            ForEach(Array(songs.prefix(4).enumerated()), id: \.element.hash) { i, s in
                if i > 0 {
                    Divider().background(Color.white.opacity(0.08))
                }
                relRow(s, list: songs)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func relRow(_ s: Song, list: [Song]) -> some View {
        HStack(spacing: 10) {
            Button {
                player.play(list, at: list.firstIndex(of: s) ?? 0, from: "歌曲相关")
            } label: {
                HStack(spacing: 10) {
                    KCover(url: s.cover, size: 44, radius: 7)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.name)
                            .font(.system(size: 14.5))
                            .foregroundColor(.white.opacity(0.92))
                            .lineLimit(1)
                        Text(s.singer)
                            .font(.system(size: 11.5))
                            .foregroundColor(.white.opacity(0.45))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { store.toggleFav(s.hash) } label: {
                Image(systemName: store.isFav(s.hash) ? "heart.fill" : "heart")
                    .font(.system(size: 16))
                    .foregroundColor(store.isFav(s.hash) ? T.accent : Color.white.opacity(0.40))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)

            Button { player.playNext([s]) } label: {
                Image(systemName: "arrow.up.forward.square")
                    .font(.system(size: 16))
                    .foregroundColor(.white.opacity(0.40))
                    .frame(width: 30, height: 34)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
    }

    // MARK: 相关 MV

    private var mvCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("相关MV")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                Text("\(mvs.count)")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.42))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.24))
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                GridItem(.flexible(), spacing: 10)],
                      spacing: 12) {
                ForEach(mvs) { mv in
                    Button { mvTarget = mv } label: { mvCell(mv) }
                        .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func mvCell(_ mv: MvItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .bottomTrailing) {
                Color.white.opacity(0.08)
                if let u = URL(string: mv.cover), !mv.cover.isEmpty {
                    LazyImage(url: u) { state in
                        if let img = state.image {
                            img.resizable().scaledToFill()
                        } else {
                            Color.clear
                        }
                    }
                }
                if mv.duration > 0 {
                    Text(mmss(mv.duration))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.42), in: Capsule())
                        .padding(5)
                }
            }
            .frame(height: 86)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            Text(mv.name)
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(mv.singer)
                .font(.system(size: 10.5))
                .foregroundColor(.white.opacity(0.42))
                .lineLimit(1)
        }
    }

    // MARK: 取数据

    private func load() {
        guard let s = player.current, loadedHash != s.hash else { return }
        loadedHash = s.hash
        album = nil
        rank = nil
        versions = []
        similar = []
        mvs = []
        introOpen = false

        if !s.albumId.isEmpty {
            Api.shared.albumInfo(id: s.albumId) { a in
                if let a = a { album = a }
            }
        }
        Api.shared.songRanking(albumAudioId: s.albumAudioId) { r in
            if let r = r, !r.rows.isEmpty { rank = r }
        }
        if !s.name.isEmpty {
            Api.shared.searchSongs(s.name) { list in
                let filtered = list.filter { $0.hash != s.hash }
                if !filtered.isEmpty { versions = Array(filtered.prefix(6)) }
            }
            Api.shared.searchMvs(s.name) { list in
                if !list.isEmpty { mvs = Array(list.prefix(6)) }
            }
        }
        if !s.singer.isEmpty {
            Api.shared.searchSongs(s.singer) { list in
                let filtered = list.filter { $0.hash != s.hash }
                if !filtered.isEmpty { similar = Array(filtered.prefix(8)) }
            }
        }
    }
}

// MARK: - 音频参数卡（放在「歌曲相关」页底部）

struct AudioParamCard: View {
    @ObservedObject var player = Player.shared
    @State private var audio: AudioInfo?
    @State private var loadedHash = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("音频参数")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .padding(.bottom, 6)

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
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onAppear { load() }
        .onChange(of: player.current?.hash) { _ in load() }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 0.6)
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.system(size: 12.5)).foregroundColor(.white.opacity(0.45))
            Spacer()
            Text(v).font(.system(size: 12.5, weight: .medium)).foregroundColor(.white.opacity(0.88))
        }
        .padding(.vertical, 9)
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
        Api.shared.audioInfo(hash: s.hash) { a in audio = a }
    }
}

// MARK: - 播放队列面板

struct QueuePanel: View {
    @ObservedObject var player = Player.shared
    @EnvironmentObject var store: Store
    /// 跟随 App 主题：播放页本身永远是深色，浮层要能单独亮起来
    var light: Bool = false
    var onClose: () -> Void

    @State private var tab = 0        // 0 正在播放 1 单曲足迹 2 歌单足迹
    @State private var editing = false

    private let tabs = ["正在播放", "单曲足迹", "歌单足迹"]

    // 两套显式配色，不受播放页强制深色影响
    private var bg: Color { light ? Color(hex: 0xFFFFFF) : Color(hex: 0x1A1E25) }
    private var txt: Color { light ? Color(hex: 0x121620) : Color(hex: 0xF2F4F8) }
    private var dim: Color { light ? Color(hex: 0x64708A) : Color(hex: 0x9AA5BA) }
    private var sub: Color { light ? Color(hex: 0x8A93A6) : Color(hex: 0x7C8798) }
    private var hair: Color { light ? Color(hex: 0xEDF1F5) : Color(hex: 0x262C36) }

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(sub.opacity(0.35))
                .frame(width: 36, height: 4)
                .padding(.top, 8)

            tabBar

            if tab == 0 {
                queueList
            } else if tab == 1 {
                footprintList
            } else {
                playlistFootprint
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(bg)
        .overlay(alignment: .bottom) { floatingBar }
    }

    // MARK: 顶部三页签

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { i in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { tab = i }
                } label: {
                    VStack(spacing: 7) {
                        Text(tabs[i])
                            .font(.system(size: 16, weight: tab == i ? .semibold : .regular))
                            .foregroundColor(tab == i ? txt : dim)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(tab == i ? T.accent : Color.clear)
                            .frame(width: 22, height: 3)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .padding(.bottom, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 6)
    }

    // MARK: 正在播放

    private var queueList: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    sourceRow
                    ForEach(player.queueSongs.indices, id: \.self) { i in
                        let s = player.queueSongs[i]
                        queueRow(song: s, index: i)
                            .id(i)
                    }
                    if player.queueSongs.isEmpty {
                        emptyText("队列是空的，去挑首歌唱").padding(.top, 24)
                    }
                }
                .padding(.bottom, 112)
            }
            .onReceive(player.$focusToken) { _ in
                guard !player.queueSongs.isEmpty else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(player.currentIndex, anchor: .center)
                }
            }
        }
    }

    private var sourceRow: some View {
        HStack(spacing: 5) {
            Image(systemName: "link")
                .font(.system(size: 11))
                .foregroundColor(sub)
            Text("来自：\(player.sourceName)")
                .font(.system(size: 12.5))
                .foregroundColor(dim)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text("已播 \(min(player.currentIndex + 1, player.queueSongs.count))/\(player.queueSongs.count)")
                .font(.system(size: 12))
                .foregroundColor(sub)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func queueRow(song s: Song, index i: Int) -> some View {
        let isCurrent = i == player.currentIndex
        return HStack(spacing: 10) {
            if editing {
                Button { player.removeAt(i) } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.red.opacity(0.85))
                        .frame(width: 24, height: 44)
                }
                .buttonStyle(.plain)
            }

            Button { player.playAt(i) } label: {
                HStack(spacing: 12) {
                    KCover(url: s.cover, size: 48, radius: 6)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.name)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundColor(isCurrent ? T.accent : txt)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Text(s.singer)
                                .font(.system(size: 12.5))
                                .foregroundColor(dim)
                                .lineLimit(1)
                            if isCurrent {
                                Text("播放中")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundColor(T.accent)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .overlay(Capsule().stroke(T.accent.opacity(0.55), lineWidth: 0.8))
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button { store.toggleFav(s.hash) } label: {
                Image(systemName: store.isFav(s.hash) ? "heart.fill" : "heart")
                    .font(.system(size: 19, weight: .light))
                    .foregroundColor(store.isFav(s.hash) ? T.accent : dim.opacity(0.85))
                    .frame(width: 34, height: 44)
            }
            .buttonStyle(.plain)

            Button { player.removeAt(i) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .light))
                    .foregroundColor(dim.opacity(0.85))
                    .frame(width: 26, height: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 5)
    }

    // MARK: 单曲足迹（最近听过的歌）

    private var footprintList: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 0) {
                if store.recent.isEmpty {
                    emptyText("还没有听歌足迹").padding(.top, 24)
                } else {
                    ForEach(store.recent.indices, id: \.self) { i in
                        let s = store.recent[i]
                        HStack(spacing: 10) {
                            Button { player.play(store.recent, at: i, from: "单曲足迹") } label: {
                                HStack(spacing: 12) {
                                    KCover(url: s.cover, size: 48, radius: 6)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(s.name)
                                            .font(.system(size: 16))
                                            .foregroundColor(txt)
                                            .lineLimit(1)
                                        Text(s.singer)
                                            .font(.system(size: 12.5))
                                            .foregroundColor(dim)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button { store.toggleFav(s.hash) } label: {
                                Image(systemName: store.isFav(s.hash) ? "heart.fill" : "heart")
                                    .font(.system(size: 19, weight: .light))
                                    .foregroundColor(store.isFav(s.hash) ? T.accent : dim.opacity(0.85))
                                    .frame(width: 34, height: 44)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 5)
                    }
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 112)
        }
    }

    // MARK: 歌单足迹（本机没记录，先给空态）

    private var playlistFootprint: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 26))
                    .foregroundColor(sub)
                Text("歌单足迹还没做")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(txt)
                Text("现在只记单曲播放记录；等接口把「最近播过的歌单」补上再来填这块")
                    .font(.system(size: 11))
                    .foregroundColor(dim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 70)
            .padding(.bottom, 112)
        }
    }

    private func emptyText(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 12.5))
            .foregroundColor(sub)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
    }

    // MARK: 底部悬浮胶囊工具条

    private var floatingBar: some View {
        HStack(spacing: 0) {
            barButton(repeatIcon, repeatTitle, active: player.repeatMode != 0) {
                player.cycleRepeat()
            }
            barButton(editing ? "checkmark" : "square.and.pencil", editing ? "完成" : "编辑", active: editing) {
                withAnimation(.easeInOut(duration: 0.18)) { editing.toggle() }
            }
            barButton("clock", "最近") { player.revealCurrent() }
            barButton("chevron.down", "收起") { onClose() }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            Capsule().fill(light ? Color.white : Color(hex: 0x2A2F38))
        )
        .overlay(
            Capsule().stroke(light ? Color(hex: 0xE7EBF1) : Color.white.opacity(0.08), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(light ? 0.10 : 0.38), radius: 14, x: 0, y: 6)
        .padding(.horizontal, 34)
        .padding(.bottom, 30)
    }

    private var repeatIcon: String {
        switch player.repeatMode {
        case 1: return "repeat.1"
        case 2: return "shuffle"
        default: return "repeat"
        }
    }

    private var repeatTitle: String {
        switch player.repeatMode {
        case 1: return "单曲"
        case 2: return "随机"
        default: return "顺序"
        }
    }

    private func barButton(_ icon: String, _ title: String, active: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                Text(title).font(.system(size: 10))
            }
            .foregroundColor(active ? T.accent : dim)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 只有上面两个角是圆的形状（播放队列浮层铺满屏幕底部时用）
struct TopRoundedShape: Shape {
    var radius: CGFloat = 20

    func path(in rect: CGRect) -> Path {
        let r = min(radius, min(rect.width, rect.height) / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        p.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY),
                       control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r),
                       control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}