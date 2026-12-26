import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit
import NukeUI
import SwiftUIIntrospect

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
            VStack(spacing: 0) {
                HStack(spacing: 11) {
                    KCover(url: s.cover, size: 40, radius: 10)
                    VStack(alignment: .leading, spacing: 2) {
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
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundColor(T.bg)
                            .frame(width: 34, height: 34)
                            .background(T.text, in: Circle())
                    }
                    .buttonStyle(KPressStyle())
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 14, weight: .bold)).foregroundColor(T.text)
                            .frame(width: 30, height: 34)
                    }
                    .buttonStyle(KPressStyle())
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 7)

                progress
            }
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(T.line, lineWidth: 0.6)
            )
            .kShadow()
            .contentShape(Rectangle())
            .onTapGesture { player.showFull = true }
        }
    }

    /// 底部细进度线：不占地方，但一眼能看到播到哪儿
    private var progress: some View {
        GeometryReader { g in
            let p = player.duration > 0
                ? min(max(player.rawTime / Double(player.duration), 0), 1)
                : 0
            ZStack(alignment: .leading) {
                Capsule().fill(T.line.opacity(0.85))
                Capsule().fill(T.accent).frame(width: g.size.width * p)
            }
        }
        .frame(height: 2.5)
        .padding(.horizontal, 12)
        .padding(.bottom, 7)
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
            // 小图还没生成时用大图兜底，保证任何情况下都有糊色背景，不会退化成纯色
            if let small = artSmall ?? art {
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
