import Foundation

#if canImport(ActivityKit)
import ActivityKit

/// 灵动岛 / 锁屏实时活动的数据契约（App 与小组件扩展共用）
@available(iOS 16.1, *)
struct LyricActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var song: String
        var singer: String
        var lyric: String
        var cover: String
        var playing: Bool
    }

    var id: String
}
#endif
