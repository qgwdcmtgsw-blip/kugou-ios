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
    /// 队列是从哪儿播起来的（队列页里显示「来自：xxx」）
    @Published var sourceName = "播放队列"
    /// 0 顺序循环 1 单曲循环 2 随机
    @Published var repeatMode = 0
    /// 点「最近」时递增，队列页据此滚到当前行
    @Published var focusToken = 0

    // 队列和下标都要能被界面观察到（删歌 / 换曲后队列页要立刻刷新）
    @Published private var queue: [Song] = []
    @Published private var index = 0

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

// MARK: - 播放页（封面大图打底，四屏左右滑动：封面 / 歌词 / 更多 / 数据）

struct PlayerView: View {
    @ObservedObject var player = Player.shared
    @Environment(\.dismiss) private var dismiss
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
                    PlayerCoverPage().tag(0)
                    PlayerLyricPage().tag(1)
                    panel(PlayerMemoryPage()).tag(2)
                    panel(PlayerDataPage()).tag(3)
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                PlayerBottomBar(page: $page)
            }
            .padding(.top, ti)
            .padding(.bottom, bi)
            .frame(width: w, height: h, alignment: .top)

            if player.showQueue {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.45)
                        .onTapGesture { player.showQueue = false }
                    QueuePanel(onClose: { player.showQueue = false })
                        .frame(height: h * 0.62)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 10)
                        .padding(.bottom, bi + 8)
                }
            }

            if player.showComments {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.45)
                        .onTapGesture { player.showComments = false }
                    CommentsView(target: .music(player.current?.albumAudioId ?? ""),
                                 onClose: { player.showComments = false })
                        .frame(height: h * 0.64)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 10)
                        .padding(.bottom, bi + 8)
                }
            }
        }
        .frame(width: w, height: h)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onAppear { loadArt() }
        .onChange(of: player.current?.hash) { _ in loadArt() }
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
                ForEach(0..<4, id: \.self) { i in
                    Circle()
                        .fill(page == i ? Color.white : Color.white.opacity(0.40))
                        .frame(width: page == i ? 7 : 5, height: page == i ? 7 : 5)
                }
            }

            HStack {
                Button { dismiss() } label: {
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

    /// 第三、四屏是白底信息页，在封面背景上套一张深色玻璃卡
    private func panel<C: View>(_ content: C) -> some View {
        content
            .background(Color(hex: 0x14161C).opacity(0.94),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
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
            iconButton("textformat.size", "词") { page = 1 }
            iconButton("arrow.down.circle", nil) {
                if let s = player.current { DL.shared.download(s) }
            }
            iconButton(liked ? "heart.fill" : "heart", nil, on: liked) {
                if let s = player.current { store.toggleFav(s.hash) }
            }
            iconButton("bubble.left", nil) { player.showComments = true }
            iconButton("list.bullet", "队列") { player.showQueue = true }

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
                    Button { page = 2 } label: {
                        Label("歌曲信息", systemImage: "info.circle")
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
        VStack(spacing: 4) {
            Slider(value: Binding(get: { scrubbing ? draft : player.progress },
                                  set: { v in
                                      draft = v
                                      scrubbing = true
                                      player.seek(to: v)
                                  }),
                   in: 0...1,
                   onEditingChanged: { editing in
                       if !editing { scrubbing = false }
                   })
                .tint(.white)

            HStack {
                Text(mmss(shownTime))
                Spacer()
                Text(mmss(player.duration))
            }
            .font(.system(size: 11))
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
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 17))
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
                        PlayerChip(text: "标准")
                        PlayerChip(text: "3D丽音")
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 14)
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

// MARK: - 第二屏：全屏歌词（歌名搬到顶部，长按歌词进入拖动定位）

struct PlayerLyricPage: View {
    @ObservedObject var player = Player.shared

    @State private var dragging = false
    @State private var selIdx = 0
    @State private var dragStart = 0

    private var cur: Int {
        player.lyric.lastIndex { $0.time <= Double(player.currentTime) } ?? -1
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            if player.lyric.isEmpty {
                Spacer()
                Hint(text: player.current == nil ? "还没在放歌" : "这首歌暂时没有歌词")
                Spacer()
            } else {
                ZStack {
                    lyricScroll
                    if dragging {
                        // 拖动定位时由这层吃掉手势，避免和 ScrollView 抢
                        Color.clear
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { v in
                                        let step = Int((v.translation.height / 44).rounded())
                                        let n = max(0, min(player.lyric.count - 1, dragStart + step))
                                        if n != selIdx { selIdx = n }
                                    }
                                    .onEnded { _ in commit() }
                            )
                    }
                }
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
                PlayerChip(text: "标准")
                PlayerChip(text: "3D丽音")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var lyricScroll: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    ForEach(Array(player.lyric.enumerated()), id: \.element.id) { i, l in
                        let active = dragging ? i == selIdx : i == cur
                        HStack(spacing: 8) {
                            if dragging && i == selIdx {
                                Text(mmss(Int(l.time)))
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.60))
                            }
                            Text(l.text)
                                .font(.system(size: active ? 17 : 15,
                                              weight: active ? .semibold : .regular))
                                .foregroundColor(active ? .white : Color.white.opacity(0.55))
                                .frame(maxWidth: .infinity,
                                       alignment: dragging ? .leading : .center)
                                .multilineTextAlignment(dragging ? .leading : .center)
                                .id(l.id)
                                .contentShape(Rectangle())
                                .onTapGesture { player.seekTo(sec: l.time) }
                                .onLongPressGesture(minimumDuration: 0.35) {
                                    selIdx = i
                                    dragStart = i
                                    withAnimation(.easeOut(duration: 0.15)) { dragging = true }
                                }
                        }
                        .padding(.horizontal, dragging ? 12 : 0)
                        .padding(.vertical, dragging && i == selIdx ? 8 : 0)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(dragging && i == selIdx ? Color.white.opacity(0.14) : Color.clear)
                        )
                    }
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 20)
            }
            .onChange(of: player.currentTime) { _ in
                guard !dragging, cur >= 0, cur < player.lyric.count else { return }
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(player.lyric[cur].id, anchor: .center)
                }
            }
            .onChange(of: selIdx) { _ in
                guard dragging, selIdx >= 0, selIdx < player.lyric.count else { return }
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(player.lyric[selIdx].id, anchor: .center)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if dragging {
                    Button { commit() } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.down")
                            Text("松手定位").font(.system(size: 10))
                        }
                        .foregroundColor(.white.opacity(0.72))
                        .padding(10)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func commit() {
        guard dragging else { return }
        if selIdx >= 0, selIdx < player.lyric.count {
            player.seekTo(sec: player.lyric[selIdx].time)
        }
        withAnimation(.easeOut(duration: 0.15)) { dragging = false }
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
    @EnvironmentObject var store: Store
    var onClose: () -> Void

    @State private var tab = 0        // 0 正在播放 1 单曲足迹 2 歌单足迹
    @State private var editing = false

    private let tabs = ["正在播放", "单曲足迹", "歌单足迹"]

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(T.sub.opacity(0.3))
                .frame(width: 38, height: 4)
                .padding(.top, 8)

            tabBar

            if tab == 0 {
                queueList
            } else if tab == 1 {
                footprintList
            } else {
                playlistFootprint
            }

            bottomBar
        }
        .background(T.card)
    }

    // MARK: 顶部三页签

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(tabs.indices, id: \.self) { i in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { tab = i }
                } label: {
                    VStack(spacing: 6) {
                        Text(tabs[i])
                            .font(.system(size: 15, weight: tab == i ? .semibold : .regular))
                            .foregroundColor(tab == i ? T.text : T.sub)
                        Rectangle()
                            .fill(tab == i ? T.accent : Color.clear)
                            .frame(width: 18, height: 2.5)
                            .clipShape(Capsule())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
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
                        Hint(text: "队列是空的，去挑首歌唱")
                            .padding(.top, 20)
                    }
                }
                .padding(.bottom, 90)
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
        HStack(spacing: 4) {
            Image(systemName: "link")
                .font(.system(size: 11))
                .foregroundColor(T.sub)
            Text("来自：\(player.sourceName)")
                .font(.system(size: 11))
                .foregroundColor(T.dim)
                .lineLimit(1)
            Text("已播 \(min(player.currentIndex + 1, player.queueSongs.count))/\(player.queueSongs.count)")
                .font(.system(size: 11))
                .foregroundColor(T.sub)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private func queueRow(song s: Song, index i: Int) -> some View {
        let isCurrent = i == player.currentIndex
        return HStack(spacing: 10) {
            if editing {
                Button { player.removeAt(i) } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.red)
                }
                .buttonStyle(.plain)
            }
            Button { player.playAt(i) } label: {
                HStack(spacing: 10) {
                    KCover(url: s.cover, size: 40, radius: 8)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.name)
                            .font(.system(size: 14, weight: isCurrent ? .semibold : .regular))
                            .foregroundColor(isCurrent ? T.accent : T.text)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Text(s.singer)
                                .font(.system(size: 11))
                                .foregroundColor(T.dim)
                                .lineLimit(1)
                            if isCurrent {
                                Text("播放中")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundColor(T.accent)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .overlay(Capsule().stroke(T.accent.opacity(0.6), lineWidth: 0.8))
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
                    .font(.system(size: 16))
                    .foregroundColor(store.isFav(s.hash) ? T.accent : T.sub)
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)

            Button { player.removeAt(i) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14))
                    .foregroundColor(T.sub)
                    .frame(width: 30, height: 34)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
    }

    // MARK: 单曲足迹（最近听过的歌）

    private var footprintList: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 0) {
                if store.recent.isEmpty {
                    Hint(text: "还没有听歌足迹").padding(.top, 20)
                } else {
                    ForEach(store.recent.indices, id: \.self) { i in
                        let s = store.recent[i]
                        HStack(spacing: 10) {
                            Button { player.play(store.recent, at: i, from: "单曲足迹") } label: {
                                HStack(spacing: 10) {
                                    KCover(url: s.cover, size: 40, radius: 8)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(s.name)
                                            .font(.system(size: 14))
                                            .foregroundColor(T.text)
                                            .lineLimit(1)
                                        Text(s.singer)
                                            .font(.system(size: 11))
                                            .foregroundColor(T.dim)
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
                                    .foregroundColor(store.isFav(s.hash) ? T.accent : T.sub)
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                    }
                }
            }
            .padding(.top, 6)
            .padding(.bottom, 90)
        }
    }

    // MARK: 歌单足迹（本机没记录，先给空态）

    private var playlistFootprint: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 26))
                    .foregroundColor(T.sub)
                Text("歌单足迹还没做")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(T.text)
                Text("现在只记单曲播放记录；等接口把「最近播过的歌单」补上再来填这块")
                    .font(.system(size: 11))
                    .foregroundColor(T.dim)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 70)
            .padding(.bottom, 90)
        }
    }

    // MARK: 底部悬浮操作条

    private var bottomBar: some View {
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
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(
            T.card
                .overlay(T.line.frame(height: 0.5), alignment: .top)
        )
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
            .foregroundColor(active ? T.accent : T.dim)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}