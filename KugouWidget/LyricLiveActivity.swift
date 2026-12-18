import SwiftUI
import WidgetKit

#if canImport(ActivityKit)
import ActivityKit

// MARK: - 锁屏实时活动卡片

@available(iOS 16.1, *)
struct LyricLockScreenView: View {
    var state: LyricActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: [wcolor(0x12C2A0), wcolor(0x1B6F8C)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "music.note")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white.opacity(0.92))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(state.song)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(state.lyric)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(wcolor(0x12C2A0))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(state.singer)
                    .font(.system(size: 11))
                    .foregroundColor(wcolor(0x9AA5BA))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

// MARK: - 灵动岛

@available(iOS 16.1, *)
struct LyricLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricActivityAttributes.self) { context in
            LyricLockScreenView(state: context.state)
                .activityBackgroundTint(wcolor(0x111318))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(wcolor(0x12C2A0))
                        Image(systemName: "music.note")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 34, height: 34)
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.song)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(context.state.singer)
                            .font(.system(size: 10))
                            .foregroundColor(wcolor(0x9AA5BA))
                            .lineLimit(1)
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 6) {
                        Image(systemName: context.state.playing ? "waveform" : "pause.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(wcolor(0x12C2A0))
                        Text(context.state.lyric)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 6)
                    .padding(.bottom, 2)
                }
            } compactLeading: {
                Image(systemName: "music.note")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(wcolor(0x12C2A0))
            } compactTrailing: {
                Image(systemName: context.state.playing ? "waveform" : "pause.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(wcolor(0x12C2A0))
            } minimal: {
                Image(systemName: "music.note")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(wcolor(0x12C2A0))
            }
            .keylineTint(wcolor(0x12C2A0))
        }
    }
}
#endif
