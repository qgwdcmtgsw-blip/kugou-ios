import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit
import NukeUI
import SwiftUIIntrospect

// MARK: - 第二屏：全屏歌词（苹果音乐观感：单列大字号，中心行加粗提亮，上下行按距离淡出缩小）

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
                ZStack {
                    // 毛玻璃底：在封面的糊色之上再压一层磨砂，歌词像浮在玻璃上
                    Rectangle()
                        .fill(.ultraThinMaterial)
                        .overlay(
                            LinearGradient(
                                colors: [Color.white.opacity(0.04), Color.clear,
                                         Color.black.opacity(0.10)],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        .ignoresSafeArea()

                    LyricScrollUIKit(
                        lines: player.lyric,
                        cur: cur,
                        style: style,
                        onPick: { idx in
                            guard idx >= 0, idx < player.lyric.count else { return }
                            player.seekTo(sec: player.lyric[idx].time)
                        }
                    )
                    // 上下两端渐隐：行淡出画面时不会硬切
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.00),
                                .init(color: .black, location: 0.10),
                                .init(color: .black, location: 0.90),
                                .init(color: .clear, location: 1.00),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
        }
    }

    /// 苹果音乐式页头：曲名一行，下面是「歌手 · 音质」，不放多余胶囊
    private var header: some View {
        VStack(spacing: 3) {
            Text(player.current?.name ?? "青岑音乐")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white.opacity(0.92))
                .lineLimit(2)
                .multilineTextAlignment(.center)
            HStack(spacing: 5) {
                Text(player.current?.singer ?? "")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.45))
                    .lineLimit(1)
                Text("·")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.28))
                Button { player.cycleQuality() } label: {
                    Text(Player.qualityLabel(store.quality))
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

/// 苹果音乐风格歌词：每行一个 UILabel，按与当前行的距离缩放淡出，切行走弹簧动画
private struct LyricScrollUIKit: UIViewRepresentable {
    let lines: [LyricLine]
    let cur: Int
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
        sv.decelerationRate = .fast

        let c = context.coordinator
        c.scrollView = sv
        c.style = style
        c.lines = lines
        c.cur = cur
        c.rebuildRows()
        c.follow(cur, animated: false)
        return sv
    }

    func updateUIView(_ sv: UIScrollView, context: Context) {
        let c = context.coordinator
        c.onPick = onPick

        let sig = "\(lines.count)-\(lines.first?.time ?? -1)-\(lines.last?.time ?? -1)"
        let needRebuild = c.rowViews.isEmpty || c.rowHeights.isEmpty
            || sig != c.linesSig || c.sig(style) != c.styleSig
        c.style = style

        if needRebuild {
            c.lines = lines
            c.cur = cur
            c.rebuildRows()
            c.followCur = -1
            c.follow(cur, animated: false)
            return
        }
        // 首帧或旋转后宽度变了，重新排一遍
        if c.lastWidth != sv.bounds.width, sv.bounds.width > 0 {
            c.layoutRows()
        }
        if c.cur != cur {
            c.cur = cur
            c.refreshRows(animated: true)
        }
        // 手动浏览期间不跟随；行索引真变了才滚动
        if !c.paused, cur >= 0, cur < c.lines.count, cur != c.followCur {
            c.followCur = cur
            c.follow(cur, animated: true)
        }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var scrollView: UIScrollView?
        var lines: [LyricLine] = []
        var cur: Int = -1
        var onPick: (Int) -> Void = { _ in }
        var style: LyricStyle

        var linesSig = ""
        var styleSig = ""

        /// 手动浏览中暂停跟随，停手 5 秒后自行恢复
        var paused = false
        var dragging = false
        var followCur = -1
        var idleWork: DispatchWorkItem?

        var rowViews: [UIView] = []
        var labels: [UILabel] = []
        var rowHeights: [CGFloat] = []
        var rowOffsets: [CGFloat] = []
        /// 上一次排版时的宽度，用来识别首帧与旋转
        var lastWidth: CGFloat = 0

        /// 左右留白，苹果音乐歌词不贴边
        private let inset: CGFloat = 30
        /// 当前行停在屏幕上 46% 处，略高于正中
        private let anchorRatio: CGFloat = 0.46

        private var pad: CGFloat { (scrollView?.bounds.height ?? 320) * anchorRatio }
        private var spacing: CGFloat { CGFloat(style.lineSpacing) }

        init(onPick: @escaping (Int) -> Void) {
            self.onPick = onPick
            self.style = LyricStyle.shared
        }

        func sig(_ s: LyricStyle) -> String {
            "\(s.fontSize)-\(s.lineSpacing)-\(s.alignIndex)-\(s.colorIndex)"
        }

        private var alignment: NSTextAlignment {
            switch style.alignIndex {
            case 0: return .left
            case 2: return .right
            default: return .center
            }
        }

        // MARK: 构建行视图

        func rebuildRows() {
            rowViews.forEach { $0.removeFromSuperview() }
            rowViews.removeAll(); labels.removeAll()
            rowHeights.removeAll(); rowOffsets.removeAll()
            guard let sv = scrollView else { return }

            for i in lines.indices {
                let row = UIView()
                row.tag = i
                row.backgroundColor = .clear
                row.addGestureRecognizer(
                    UITapGestureRecognizer(target: self, action: #selector(rowTapped(_:)))
                )

                let lab = UILabel()
                lab.numberOfLines = 0
                lab.lineBreakMode = .byWordWrapping
                lab.textAlignment = alignment
                lab.textColor = .white
                lab.text = lines[i].text
                row.addSubview(lab)

                sv.addSubview(row)
                rowViews.append(row)
                labels.append(lab)
            }

            linesSig = "\(lines.count)-\(lines.first?.time ?? -1)-\(lines.last?.time ?? -1)"
            styleSig = sig(style)
            layoutRows()
            refreshRows(animated: false)
        }

        // MARK: 排版

        /// 用当前字号实测折行高度，保证长句换行也不会压到下一行
        private func measure(_ text: String, width: CGFloat) -> CGFloat {
            let lab = UILabel()
            lab.font = UIFont.systemFont(ofSize: CGFloat(style.fontSize), weight: .semibold)
            lab.numberOfLines = 0
            lab.lineBreakMode = .byWordWrapping
            lab.text = text
            let h = lab.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
            return max(ceil(h), ceil(CGFloat(style.fontSize) * 1.25))
        }

        func layoutRows() {
            guard let sv = scrollView, !rowViews.isEmpty, sv.bounds.width > 0 else { return }
            let width = sv.bounds.width
            let labelWidth = max(width - inset * 2, 80)
            rowHeights = lines.map { measure($0.text, width: labelWidth) }
            var y = pad
            rowOffsets = []
            for i in lines.indices {
                rowOffsets.append(y)
                rowViews[i].frame = CGRect(x: 0, y: y, width: width, height: rowHeights[i])
                labels[i].frame = CGRect(x: inset, y: 0, width: labelWidth, height: rowHeights[i])
                y += rowHeights[i] + spacing
            }
            let contentH = pad * 2 + rowHeights.reduce(0, +)
                + spacing * CGFloat(max(0, lines.count - 1))
            sv.contentSize = CGSize(width: width, height: contentH)
            lastWidth = width
        }

        // MARK: 样式

        func refreshRows(animated: Bool) {
            let base = CGFloat(style.fontSize)
            let idx = min(max(style.colorIndex, 0), LyricStyle.palette.count - 1)
            let hi = UIColor(hex: LyricStyle.palette[idx].hex)
            let align = alignment

            let apply = {
                for i in self.labels.indices {
                    let lab = self.labels[i]
                    let d = self.cur < 0 ? 9 : abs(i - self.cur)
                    let active = (i == self.cur)
                    // 越远离当前行越小越淡，苹果音乐的层次感就靠这个
                    let scale: CGFloat = active ? 1.0 : (d <= 1 ? 0.94 : (d == 2 ? 0.90 : 0.87))
                    let alpha: CGFloat = active ? 1.0 : (d <= 1 ? 0.55 : (d == 2 ? 0.36 : 0.22))

                    lab.font = UIFont.systemFont(ofSize: base, weight: active ? .semibold : .regular)
                    lab.textColor = active ? hi : .white
                    lab.textAlignment = align
                    lab.alpha = alpha

                    // 以中心缩放，再补一个位移，让左对齐时文字左边缘不动
                    var t = CGAffineTransform(scaleX: scale, y: scale)
                    let w = lab.bounds.width
                    switch self.style.alignIndex {
                    case 0: t.tx = -(1 - scale) * w / 2
                    case 2: t.tx = (1 - scale) * w / 2
                    default: break
                    }
                    lab.transform = t
                }
            }

            guard animated else { apply(); return }
            UIView.animate(
                withDuration: 0.45,
                delay: 0,
                usingSpringWithDamping: 0.88,
                initialSpringVelocity: 0.25,
                options: [.allowUserInteraction, .beginFromCurrentState],
                animations: apply
            )
        }

        // MARK: 跟随

        private func contentHeight() -> CGFloat {
            pad * 2 + rowHeights.reduce(0, +) + spacing * CGFloat(max(0, lines.count - 1))
        }

        func follow(_ idx: Int, animated: Bool) {
            guard let sv = scrollView,
                  idx >= 0, idx < rowOffsets.count, idx < rowHeights.count else { return }
            let rowCenter = rowOffsets[idx] + rowHeights[idx] / 2
            let maxY = max(0, contentHeight() - sv.bounds.height)
            let y = min(max(0, rowCenter - sv.bounds.height * anchorRatio), maxY)
            sv.setContentOffset(CGPoint(x: 0, y: y), animated: animated)
        }

        // MARK: UIScrollViewDelegate

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            dragging = true
            paused = true
            idleWork?.cancel()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard dragging else { return }
            idleWork?.cancel()   // 滚动还在继续，刷新空闲计时
            startIdle()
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

        /// 连续 5 秒没有滚动动作，退出浏览态并回到当前行
        private func startIdle() {
            idleWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.paused = false
                self.dragging = false
                self.followCur = -1
                self.follow(self.cur, animated: true)
            }
            idleWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
        }

        // MARK: 点行跳转

        @objc private func rowTapped(_ g: UITapGestureRecognizer) {
            guard let row = g.view, row.tag >= 0, row.tag < lines.count else { return }
            pick(row.tag)
        }

        private func pick(_ i: Int) {
            idleWork?.cancel()
            onPick(i)
            paused = false
            dragging = false
            followCur = -1
            follow(i, animated: true)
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

            sliderRow("字号", value: $style.fontSize, range: 18...36)
            sliderRow("行距", value: $style.lineSpacing, range: 0...30)

            colorRow
            alignRow
        }
        .padding(.bottom, 24)
        .background(Color(hex: 0x16191F),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: CGFloat(style.lineSpacing) * 0.46) {
            Text("思念的海啸 把我困在孤岛")
                .font(.system(size: CGFloat(style.fontSize), weight: .semibold))
                .foregroundColor(style.highlight)
            Text("漂流瓶写着 你别走好不好")
                .font(.system(size: CGFloat(style.fontSize) * 0.94))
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

}
