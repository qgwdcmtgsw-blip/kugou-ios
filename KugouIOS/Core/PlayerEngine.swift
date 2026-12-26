import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit
import NukeUI
import SwiftUIIntrospect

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

// MARK: - 歌词显示设置（行距 / 字号 / 高亮色 / 对齐，存本地；默认取苹果音乐观感）

final class LyricStyle: ObservableObject {
    static let shared = LyricStyle()

    /// 可选高亮色（默认白，和苹果音乐一致）
    static let palette: [(name: String, hex: UInt32)] = [
        ("白", 0xFFFFFF), ("黄", 0xFFE14D), ("青", 0x12C2A0),
        ("蓝", 0x4C9BFF), ("粉", 0xFF7BA8), ("紫", 0xB07BFF),
    ]

    @Published var lineSpacing: Double { didSet { d.set(lineSpacing, forKey: "lyricLineSpacing") } }
    @Published var fontSize: Double { didSet { d.set(fontSize, forKey: "lyricFontSize") } }
    @Published var colorIndex: Int { didSet { d.set(colorIndex, forKey: "lyricColorIndex") } }
    /// 0 左 1 中 2 右
    @Published var alignIndex: Int { didSet { d.set(alignIndex, forKey: "lyricAlignIndex") } }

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
        // v2：整页换成苹果音乐观感，旧版的字号/对齐/逐字偏好一次性覆盖掉
        let migrated = (u.object(forKey: "lyricStyleV2") as? Bool) ?? false
        if migrated {
            lineSpacing = u.object(forKey: "lyricLineSpacing") as? Double ?? 16
            fontSize = u.object(forKey: "lyricFontSize") as? Double ?? 26
            colorIndex = u.object(forKey: "lyricColorIndex") as? Int ?? 0
            alignIndex = u.object(forKey: "lyricAlignIndex") as? Int ?? 0
        } else {
            lineSpacing = 16
            fontSize = 26
            colorIndex = 0
            alignIndex = 0
            u.set(true, forKey: "lyricStyleV2")
            u.set(16.0, forKey: "lyricLineSpacing")
            u.set(26.0, forKey: "lyricFontSize")
            u.set(0, forKey: "lyricColorIndex")
            u.set(0, forKey: "lyricAlignIndex")
        }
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
    /// 队列放到尾时的续歌方式（电台/私人 FM 用），返回新歌就接着放
    var refill: ((@escaping ([Song]) -> Void) -> Void)?
    private var refilling = false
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
        // 电话/其它 App 打断后恢复；同时让系统把远程控制事件交给本 App
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] n in
            guard let self = self,
                  let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            if type == .began {
                self.playing = false
            } else {
                let opt = (n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt)
                    .flatMap { AVAudioSession.InterruptionOptions(rawValue: $0) }
                try? AVAudioSession.sharedInstance().setActive(true)
                if opt?.contains(.shouldResume) == true, self.current != nil {
                    self.av.play()
                    self.playing = true
                }
                self.updateNowPlaying()
            }
        }
        DispatchQueue.main.async { UIApplication.shared.beginReceivingRemoteControlEvents() }
        setupRemote()
    }

    // MARK: 播放控制

    func play(_ songs: [Song], at: Int = 0, from: String = "播放队列") {
        guard !songs.isEmpty, at < songs.count else { return }
        queue = songs.map { Store.normalized($0) }
        index = at
        sourceName = from
        refill = nil
        refilling = false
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
        // 顺序播放到队列末尾：有续歌方式就补一批，补不到再回到开头
        if auto, repeatMode == 0, index >= queue.count - 1, let more = refill, !refilling {
            refilling = true
            let before = queue.count
            more { [weak self] list in
                guard let self = self else { return }
                self.refilling = false
                var seen = Set(self.queue.map { $0.hash })
                for s in list where !seen.contains(s.hash) {
                    self.queue.append(Store.normalized(s))
                    seen.insert(s.hash)
                }
                if self.queue.count > before {
                    self.index = min(before, self.queue.count - 1)
                } else {
                    self.index = (self.index + 1) % self.queue.count
                }
                self.load()
            }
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
            MPMediaItemPropertyAlbumTitle: s.album.isEmpty ? "青岑音乐" : s.album,
            MPMediaItemPropertyPlaybackDuration: Double(duration),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(currentTime),
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyIsLiveStream: false,
            // 系统靠这几个字段确认「正在播放的是哪个 App 的哪条内容」，
            // 缺了它，点锁屏 / 灵动岛卡片时可能唤不起本 App
            MPNowPlayingInfoPropertyExternalContentIdentifier: "kuge:\(s.hash)",
        ]
        if let asset = URL(string: "kugemusic://song/\(s.hash)") {
            info[MPNowPlayingInfoPropertyAssetURL] = asset
        }
        if #available(iOS 13.0, *) {
            MPNowPlayingInfoCenter.default().playbackState = playing ? .playing : .paused
        }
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
