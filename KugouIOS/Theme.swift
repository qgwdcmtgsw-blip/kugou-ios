import SwiftUI
import UIKit

/// 设计令牌：跟安卓端、网页端同一套（青绿 accent / 卡片化 / 大圆角）
enum T {
    static let accent = Color(hex: 0x12C2A0)
    static let accentDeep = Color(hex: 0x0EA5A0)

    static let bg = dyn(0xF4F6F8, 0x0E1013)
    static let card = dyn(0xFFFFFF, 0x1A1E25)
    static let cardSoft = dyn(0xFFFFFF, 0x161A20)
    static let text = dyn(0x121620, 0xF2F4F8)
    static let dim = dyn(0x64708A, 0x9AA5BA)
    static let sub = dyn(0x8A93A6, 0x7C8798)
    static let line = dyn(0xE6EAF0, 0x262C36)
    static let fill = dyn(0xEDF1F5, 0x232932)

    /// 歌单简介页（对齐 iOS 客户端的蜜桃渐变）
    static let peachTop = dyn(0xFDE6DA, 0x2B1E19)
    static let peachBottom = dyn(0xF6D6C4, 0x15100E)
    static let chip = dyn(0xF3ECEF, 0x33FFFFFF)
    static let muted = dyn(0xA08C82, 0x8E7E75)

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
    /// 白/卡片底 + 圆角
    func kCard(_ radius: CGFloat = 14) -> some View {
        background(T.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    func kShadow() -> some View {
        shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
    }
}

/// 统一的封面图（失败/加载中给灰底占位）
struct KCover: View {
    let url: String
    var size: CGFloat? = nil
    var radius: CGFloat = 10
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if url.hasPrefix("/"), let img = UIImage(contentsOfFile: url) {
                // 离线模式下用下载时缓存的本地封面
                Image(uiImage: img).resizable().scaledToFill()
            } else if let u = URL(string: url), !url.isEmpty, url.hasPrefix("http") {
                AsyncImage(url: u, transaction: .init(animation: .easeOut(duration: 0.15))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        T.fill
                    }
                }
            } else {
                T.fill
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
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
}
