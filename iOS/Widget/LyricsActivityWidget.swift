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

/// The card's contents: the song in small letters, the current line large in the album's colors,
/// a bar filling as the line is sung, and the next line beneath.
struct LockScreenLyrics: View {
    var state: LyricsActivityAttributes.ContentState
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            if !state.title.isEmpty {
                Text(state.artist.isEmpty ? state.title : "\(state.title) · \(state.artist)")
                    .font(.system(size: 11, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            switch state.phase {
            case .lyrics:
                line
                    .id(state.lineStart)
                    .transition(.push(from: .bottom))
                progress
                if !state.next.isEmpty {
                    Text(state.next)
                        .font(.system(size: compact ? 13 : 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
            case .instrumental:
                Text("♪  ♪  ♪")
                    .font(.system(size: compact ? 20 : 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: state.accent))
                progress
                if !state.next.isEmpty {
                    Text(state.next)
                        .font(.system(size: compact ? 13 : 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
            case .searching:
                status("Finding the lyrics…")
            case .noLyrics:
                status("No synced lyrics for this song")
            case .waiting:
                status("Play something in Apple Music")
            }
        }
        .padding(.horizontal, compact ? 4 : 18)
        .padding(.vertical, compact ? 2 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .shadow(color: .black.opacity(state.background == .clear ? 0.5 : 0), radius: 3, y: 1)
    }

    /// The current line, each word in its color, the sung one boxed when the card follows words.
    private var line: some View {
        let size: CGFloat = compact ? 20 : 28
        return WrappingWords(spacing: size * 0.28, lineSpacing: 2) {
            ForEach(Array(state.words.enumerated()), id: \.offset) { index, word in
                HStack(spacing: 4) {
                    let boxed = index == state.sungIndex
                    Text(word.text)
                        .font(.system(size: size, weight: .bold, design: .rounded))
                        .foregroundStyle(boxed ? Color(hex: state.boxText) : Color(hex: word.color))
                        .padding(.horizontal, boxed ? 5 : 0)
                        .background {
                            if boxed {
                                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex: state.box))
                            }
                        }
                    if let icon = word.icon {
                        if word.iconIsEmoji {
                            Text(icon).font(.system(size: size * 0.75))
                        } else {
                            Image(systemName: icon)
                                .font(.system(size: size * 0.72, weight: .bold))
                                .foregroundStyle(Color(hex: word.color))
                        }
                    }
                }
                .fixedSize()
            }
        }
        .lineLimit(2)
    }

    @ViewBuilder
    private var progress: some View {
        if state.isPlaying, state.lineEnd > state.lineStart, state.lineEnd > .now {
            ProgressView(timerInterval: state.lineStart...state.lineEnd, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(Color(hex: state.accent))
            .frame(height: 4)
        }
    }

    private func status(_ text: String) -> some View {
        Text(text)
            .font(.system(size: compact ? 15 : 19, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.8))
    }
}

/// Words laid out left to right, wrapping onto a new row when one doesn't fit.
struct WrappingWords: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let added = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += added
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

extension Color {
    /// An sRGB color from "RRGGBB" (with or without "#"), mixed `darkenedBy` (0...1) toward black;
    /// white when it can't be read.
    init(hex: String, darkenedBy darkness: Double = 0) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else {
            self = .white
            return
        }
        let keep = 1 - min(max(darkness, 0), 1)
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255 * keep, green: Double((value >> 8) & 0xFF) / 255 * keep,
                  blue: Double(value & 0xFF) / 255 * keep, opacity: 1)
    }
}
