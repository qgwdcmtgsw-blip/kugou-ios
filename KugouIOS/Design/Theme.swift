import SwiftUI
import UIKit
import NukeUI

/// 设计令牌：跟安卓端、网页端同一套（青绿 accent / 卡片化 / 大圆角）
enum T {
    // MARK: 主色
    static let accent = Color(hex: 0x23D3B0)
    static let accentDeep = Color(hex: 0x0FA98C)
    /// 主色淡底（chip / 高亮块用）
    static let accentSoft = dyn(0xDFF8F1, 0x0E2B26)
    /// 辅助色：靛紫，只用于渐变与强调描边
    static let violet = Color(hex: 0x6E7BFF)

    // MARK: 底色与层次
    /// 页面底色：亮色偏冷白，暗色压深一档，让卡片能"浮"起来
    static let bg = dyn(0xF4F6FA, 0x07090D)
    static let card = dyn(0xFFFFFF, 0x12161D)
    static let cardSoft = dyn(0xFAFBFD, 0x0D1117)
    static let text = dyn(0x0B0F16, 0xF4F7FA)
    static let dim = dyn(0x55607A, 0x99A3B5)
    static let sub = dyn(0x8892A6, 0x74808F)
    static let line = dyn(0xE6EAF2, 0x1E2430)
    static let fill = dyn(0xEDF0F6, 0x1A2029)
    /// 占位渐变的深端
    static let fillDeep = dyn(0xE2E7EF, 0x232A35)

    /// 品牌渐变（主色 → 靛紫），只用在少数强调位
    static var brandGradient: LinearGradient {
        LinearGradient(colors: [accent, violet],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    // MARK: 圆角（三级，全项目统一）
    enum r {
        /// 卡片、面板
        static let card: CGFloat = 20
        /// 封面图
        static let cover: CGFloat = 14
        /// 列表缩略图
        static let thumb: CGFloat = 10
        /// 小标签
        static let chip: CGFloat = 12
    }

    // MARK: 间距（4pt 网格）
    enum sp {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    // MARK: 歌单简介页（对齐 iOS 客户端的蜜桃渐变）
    static let peachTop = dyn(0xFDE6DA, 0x2B1E19)
    static let peachBottom = dyn(0xF6D6C4, 0x15100E)
    static let chip = dyn(0xF3ECEF, 0x33FFFFFF)
    static let muted = dyn(0xA08C82, 0x8E7E75)
    /// 分段控件选中块（比 fill 亮/暗一档，保证两种主题下都看得出选中）
    static let segOn = dyn(0xFFFFFF, 0x333B46)

    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension View {
    /// 卡片底 + 圆角 + 0.5pt 描边（描边是层次感的关键，暗色下尤其明显）
    func kCard(_ radius: CGFloat = T.r.card) -> some View {
        background(T.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(T.line, lineWidth: 0.5)
            )
    }

    /// 卡片投影：更浅、更贴身，避免脏灰
    func kShadow() -> some View {
        shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 3)
    }

    /// 0.5pt 分隔线（跟描边同色系）
    func kSeparator() -> some View {
        overlay(alignment: .bottom) {
            Rectangle()
                .fill(T.line.opacity(0.9))
                .frame(height: 0.5)
        }
    }
}

/// 按下反馈：轻微缩放 + 降透明，比默认高亮柔和
struct KPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 统一的封面图（加载中给渐变占位 + 音符图标，不再是死灰块）
struct KCover: View {
    let url: String
    var size: CGFloat? = nil
    var radius: CGFloat = T.r.cover
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if url.hasPrefix("/"), let img = UIImage(contentsOfFile: url) {
                // 离线模式下用下载时缓存的本地封面
                Image(uiImage: img).resizable().scaledToFill()
            } else if let u = URL(string: url), !url.isEmpty, url.hasPrefix("http") {
                LazyImage(url: u) { state in
                    if let image = state.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
    }

    /// 占位：对角渐变 + 低透明音符，比纯色块有质感
    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [T.fill, T.fillDeep],
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing)
            Image(systemName: "music.note")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(T.sub.opacity(0.4))
        }
    }
}

/// 数字缩写：12345 -> 1.2万
func numText(_ n: Int) -> String {
    if n <= 0 { return "" }
    if n >= 100_000_000 { return String(format: "%.1f亿", Double(n) / 100_000_000) }
    if n >= 10_000 { return String(format: "%.1f万", Double(n) / 10_000) }
    return "\(n)"
}

func mmss(_ sec: Int) -> String {
    if sec <= 0 { return "--:--" }
    return String(format: "%d:%02d", sec / 60, sec % 60)
}

extension View {
    /// 让导航栏背景透明（iOS 16 才有 toolbarBackground，15 上保持原样）
    @ViewBuilder
    func kClearNavBar() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbarBackground(.hidden, for: .navigationBar)
        } else {
            self
        }
    }

    /// 二级页统一导航栏：实底页面底色 + 16pt 半粗标题 + 主题色返回箭头 + 胶囊按钮
    @ViewBuilder
    func kNav(_ title: String) -> some View {
        if #available(iOS 16.0, *) {
            self
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(T.bg, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .tint(T.text)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text(title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(T.text)
                            .lineLimit(1)
                    }
                }
        } else {
            self
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .tint(T.text)
        }
    }
}
