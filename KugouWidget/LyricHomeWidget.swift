import SwiftUI
import WidgetKit

// MARK: - 组件内部用的十六进制颜色（不依赖主工程 Theme.swift）

func wcolor(_ v: Int, _ alpha: Double = 1) -> Color {
    Color(.sRGB,
          red: Double((v >> 16) & 0xFF) / 255,
          green: Double((v >> 8) & 0xFF) / 255,
          blue: Double(v & 0xFF) / 255,
          opacity: alpha)
}

extension View {
    /// iOS 17 起小组件必须用 containerBackground，低版本退回普通背景
    @ViewBuilder
    func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(color, for: .widget)
        } else {
            self.background(color)
        }
    }
}

// MARK: - 桌面小组件

struct NowEntry: TimelineEntry {
    var date: Date
    var song: String
    var singer: String
    var lyric: String
    var playing: Bool

    static let empty = NowEntry(date: Date(), song: "", singer: "", lyric: "", playing: false)

    static func load() -> NowEntry {
        guard let d = UserDefaults(suiteName: "group.top.cunc.kugouios"),
              let p = d.dictionary(forKey: "now") else { return .empty }
        return NowEntry(date: Date(),
                        song: p["song"] as? String ?? "",
                        singer: p["singer"] as? String ?? "",
                        lyric: p["lyric"] as? String ?? "",
                        playing: p["playing"] as? Bool ?? false)
    }
}

struct NowProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowEntry {
        NowEntry(date: Date(), song: "青岑音乐", singer: "点开继续播放", lyric: "歌词会跟着唱到哪一句", playing: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (NowEntry) -> Void) {
        completion(NowEntry.load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowEntry>) -> Void) {
        let entry = NowEntry.load()
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(120))))
    }
}

struct LyricHomeView: View {
    @Environment(\.widgetFamily) var family
    var entry: NowEntry

    var body: some View {
        let empty = entry.song.isEmpty
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [wcolor(0x12C2A0, 0.95), wcolor(0x1B6F8C, 0.95)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "music.note")
                    .font(.system(size: family == .systemSmall ? 18 : 22, weight: .bold))
                    .foregroundColor(.white.opacity(0.92))
            }
            .frame(width: family == .systemSmall ? 42 : 54,
                   height: family == .systemSmall ? 42 : 54)

            VStack(alignment: .leading, spacing: 3) {
                Text(empty ? "青岑音乐" : entry.song)
                    .font(.system(size: family == .systemSmall ? 12 : 14, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(empty ? "点开继续播放" : entry.singer)
                    .font(.system(size: 10))
                    .foregroundColor(wcolor(0x9AA5BA))
                    .lineLimit(1)
                Text(entry.lyric.isEmpty ? (entry.playing ? "纯音乐，请欣赏" : "已暂停") : entry.lyric)
                    .font(.system(size: family == .systemSmall ? 11 : 13, weight: .medium))
                    .foregroundColor(empty ? wcolor(0x7C8798) : wcolor(0x12C2A0))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
        .widgetBackground(wcolor(0x111318))
    }
}

struct LyricHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LyricHomeWidget", provider: NowProvider()) { entry in
            LyricHomeView(entry: entry)
        }
        .configurationDisplayName("正在播放")
        .description("显示当前歌曲和实时歌词")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
