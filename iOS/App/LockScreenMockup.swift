import SwiftUI

/// A stand-in lock screen with the real card on it, in the chosen background — for checking the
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
                LockScreenLyrics(state: state)
                    .background {
                        switch state.background {
                        case .clear: Color.clear
                        case .glass: Rectangle().fill(.ultraThinMaterial)
                        case .tinted: Color(hex: state.accent, darkenedBy: 0.72).opacity(0.75)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .frame(maxWidth: 620)
                .padding(.bottom, 90)
            }
            .padding(.horizontal, 24)
        }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
    }
}
