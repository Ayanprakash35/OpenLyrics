import SwiftUI

/// A stand-in lock screen with the real card on it, in all three backgrounds — for checking the
/// card's look where the simulator won't draw Live Activities. Opened with `-lockScreenMockup`.
struct LockScreenMockup: View {
    var state: LyricsActivityAttributes.ContentState

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.12, green: 0.18, blue: 0.38), Color(red: 0.45, green: 0.22, blue: 0.42), Color(red: 0.95, green: 0.55, blue: 0.4)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                Text(Date.now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.top, 70)
                Text(Date.now, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                    .font(.system(size: 120, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                VStack(spacing: 14) {
                    ForEach(LyricsActivityAttributes.Background.allCases, id: \.self) { background in
                        var card = state
                        let _ = card.background = background
                        LockScreenLyrics(state: card)
                            .background {
                                switch background {
                                case .clear: Color.clear
                                case .glass: Rectangle().fill(.ultraThinMaterial)
                                case .tinted: Color(hex: card.accent, darkenedBy: 0.72).opacity(0.75)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .frame(maxWidth: 520)
                            .overlay(alignment: .topTrailing) {
                                Text(background.rawValue).font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.5)).padding(8)
                            }
                    }
                }
                .padding(.bottom, 90)
            }
            .padding(.horizontal, 24)
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
    }
}
