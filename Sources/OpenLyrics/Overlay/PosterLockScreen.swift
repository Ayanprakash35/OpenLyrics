import AppKit
import Collaboration
import SwiftUI

/// What a full-screen poster covers on the lock screen, drawn back on top of it: the date and
/// time at the top, and your picture and name at the bottom, in ink that suits each poster.
struct PosterLockChrome: View {
    var style: KineticStyle
    var size: CGSize
    /// The track name, under the time, when it's wanted.
    var caption: String?

    var body: some View {
        let ink = Self.ink(for: style)
        let shadow = ink.light ? Color.black.opacity(0.28) : Color.white.opacity(0.45)
        let unit = size.height
        VStack(spacing: 0) {
            TimelineView(.everyMinute) { context in
                VStack(spacing: unit * 0.002) {
                    Text(context.date, format: .dateTime.weekday(.wide).month(.wide).day())
                        .font(.system(size: unit * 0.024, weight: .semibold))
                    Text(context.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                        .font(.system(size: unit * 0.115, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if let caption {
                        Text(caption)
                            .font(.system(size: unit * 0.018, weight: .medium))
                            .opacity(0.8)
                            .lineLimit(1)
                            .padding(.top, unit * 0.004)
                    }
                }
            }
            .padding(.horizontal, unit * 0.06)
            .padding(.vertical, unit * 0.012)
            .background(backing(unit))
            .padding(.top, unit * 0.033)
            Spacer(minLength: 0)
            VStack(spacing: unit * 0.012) {
                Group {
                    if let picture = Self.picture {
                        Image(nsImage: picture).resizable().scaledToFill()
                    } else {
                        Image(systemName: "person.crop.circle.fill").resizable().scaledToFit().opacity(0.7)
                    }
                }
                .frame(width: unit * 0.058, height: unit * 0.058)
                .clipShape(Circle())
                Text(Self.name).font(.system(size: unit * 0.017, weight: .semibold))
            }
            .padding(.horizontal, unit * 0.05)
            .padding(.vertical, unit * 0.012)
            .background(backing(unit))
            .padding(.bottom, unit * 0.063)
        }
        .foregroundStyle(ink.color)
        .shadow(color: shadow, radius: unit * 0.008)
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    /// On the pale pages full of type, a soft patch of the page's own color behind the clock and
    /// the name, so they read over the words.
    @ViewBuilder
    private func backing(_ unit: CGFloat) -> some View {
        if let page = Self.page(for: style) {
            // Spread past the text and blurred soft, solid in the middle.
            Capsule().fill(page).padding(-unit * 0.025).blur(radius: unit * 0.03)
        }
    }

    private static func page(for style: KineticStyle) -> Color? {
        switch style {
        case .marker: MarkerConfig.page.color
        case .ticker: Color(hex: 0xE4E7FF)
        default: nil
        }
    }

    /// Ink for each poster: light on the dark ones, dark on the pale pages.
    static func ink(for style: KineticStyle) -> (color: Color, light: Bool) {
        switch style {
        case .marker: (Color(hex: 0x1C1E3A).opacity(0.88), false)
        case .ticker: (Color(hex: 0x1A1B52).opacity(0.88), false)
        case .cascadeNight: (Color.white.opacity(0.85), true)
        default: (Color.white.opacity(0.9), true)
        }
    }

    /// Your account picture and name, looked up once.
    private static let picture: NSImage? = CBUserIdentity(posixUID: getuid(), authority: .default())?.image
    private static let name: String = NSFullUserName()
}
