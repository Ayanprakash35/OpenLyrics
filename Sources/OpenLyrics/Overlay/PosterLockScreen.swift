import AppKit
import Collaboration
import LocalAuthentication
import SwiftUI

/// What a full-screen poster covers on the lock screen, drawn back on top of it just as macOS has
/// it: the date and your clock at the top, your picture and name at the bottom.
struct PosterLockChrome: View {
    var style: KineticStyle
    var size: CGSize
    /// Points here for each point on the screen this stands for: less than 1 in a preview.
    var scale: CGFloat = 1
    /// The track name, under the time, when it's wanted.
    var caption: String?
    /// Plain digits instead of Apple's glass, which can't be drawn into a picture.
    var forPicture = false
    /// Your picture and name; left out where there's nothing to sign in to.
    var showsAccount = true

    private typealias Layout = LockScreenLayout

    var body: some View {
        let ink = Self.ink(for: style)
        let height = size.height
        let point = scale
        let dateSize = height * Layout.dateSize, timeSize = height * Layout.timeSize
        let dateBaseline = height * Layout.dateBaseline
        let timeBaseline = dateBaseline + dateSize * Layout.timeBaseline
        let hintBaseline = height * (1 - Layout.hintBaseline)
        let nameBaseline = hintBaseline - Layout.nameAboveHint * point
        TimelineView(.everyMinute) { context in
            ZStack(alignment: .top) {
                // Holds the whole screen, so every baseline below counts from its top.
                Color.clear
                backing(height, width: 0.5, from: 0.02, to: 0.28)
                if style == .cascade {
                    // Many covers have their title right where the clock goes.
                    Ellipse().fill(.black.opacity(0.78))
                        .frame(width: height * 0.6, height: height * 0.2)
                        .blur(radius: height * 0.035)
                        .alignmentGuide(.top) { _ in -height * 0.065 }
                }
                if showsAccount { backing(height, width: 0.36, from: 0.8, to: 0.975) }
                line(at: dateBaseline, size: dateSize) {
                    Text(Self.dateFormatter.string(from: context.date)).font(.system(size: dateSize, weight: .medium))
                }
                LockScreenTime(date: context.date, baseline: timeBaseline, size: timeSize, style: LockScreenClock.shared.style,
                               plain: ink.light && !forPicture ? nil : ink.color)
                if let caption {
                    line(at: timeBaseline + timeSize * 0.24, size: 13 * point) {
                        Text(caption).font(.system(size: 13 * point, weight: .medium)).lineLimit(1).opacity(0.8)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.6), value: caption)
                    }
                }
                if showsAccount {
                    picture
                        .frame(width: Layout.pictureDiameter * point, height: Layout.pictureDiameter * point)
                        .clipShape(Circle())
                        .alignmentGuide(.top) { $0[VerticalAlignment.center] - (nameBaseline - Layout.pictureAboveName * point) }
                    line(at: nameBaseline, size: Layout.nameSize * point) {
                        Text(Self.name).font(.system(size: Layout.nameSize * point, weight: .semibold))
                    }
                    line(at: hintBaseline, size: Layout.hintSize * point) {
                        Text(Self.hint).font(.system(size: Layout.hintSize * point, weight: .regular)).opacity(0.85)
                    }
                }
            }
            .frame(width: size.width, height: height, alignment: .top)
        }
        .foregroundStyle(ink.color)
        .allowsHitTesting(false)
    }

    /// One line of text with its baseline at `y`, under the lock screen's soft shadow.
    private func line(at y: CGFloat, size: CGFloat, @ViewBuilder text: () -> some View) -> some View {
        text()
            .fixedSize()
            .shadow(color: Self.ink(for: style).light ? .black.opacity(0.5) : .white.opacity(0.45), radius: size * 0.3)
            .alignmentGuide(.top) { $0[.firstTextBaseline] - y }
    }

    @ViewBuilder
    private var picture: some View {
        if let picture = Self.accountPicture {
            Image(nsImage: picture).resizable().scaledToFill()
        } else {
            Image(systemName: "person.crop.circle.fill").resizable().scaledToFit().opacity(0.7)
        }
    }

    /// "Sun Dec 13", as the lock screen writes it.
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEMMMd")
        formatter.dateFormat = formatter.dateFormat.replacingOccurrences(of: ",", with: "")
        return formatter
    }()

    private static let hint: String = LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        ? "Touch ID or Enter Password" : "Enter Password"

    /// On the pale pages full of type, a soft patch of the page's own color behind the clock and
    /// the name, so they read over the words.
    @ViewBuilder
    private func backing(_ height: CGFloat, width: CGFloat, from top: CGFloat, to bottom: CGFloat) -> some View {
        if let page = Self.page(for: style) {
            // Spread past the text and blurred soft, solid in the middle.
            RoundedRectangle(cornerRadius: height * 0.05).fill(page)
                .frame(width: height * width, height: height * (bottom - top))
                .blur(radius: height * 0.018)
                .alignmentGuide(.top) { _ in -height * top }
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
    private static let accountPicture: NSImage? = CBUserIdentity(posixUID: getuid(), authority: .default())?.image
    private static let name: String = NSFullUserName()
}
