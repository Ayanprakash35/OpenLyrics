import ActivityKit
import SwiftUI
import WidgetKit

@main
struct LyricsWidgets: WidgetBundle {
    var body: some Widget {
        LyricsActivityWidget()
    }
}

/// The lyrics on the lock screen (and, on iPhone, in the Dynamic Island).
struct LyricsActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LyricsActivityAttributes.self) { context in
            LockScreenLyrics(state: context.state)
                .activityBackgroundTint(background(for: context.state))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    LockScreenLyrics(state: context.state, compact: true)
                }
            } compactLeading: {
                Image(systemName: "music.quarternote.3")
                    .foregroundStyle(Color(hex: context.state.accent))
            } compactTrailing: {
                Text(context.state.words.first?.text ?? "")
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .frame(maxWidth: 64)
            } minimal: {
                Image(systemName: "music.quarternote.3")
                    .foregroundStyle(Color(hex: context.state.accent))
            }
        }
    }

    private func background(for state: LyricsActivityAttributes.ContentState) -> Color? {
        switch state.background {
        case .clear: .clear
        case .glass: nil
        case .tinted: Color(hex: state.accent, darkenedBy: 0.72).opacity(0.75)
        }
    }
}

