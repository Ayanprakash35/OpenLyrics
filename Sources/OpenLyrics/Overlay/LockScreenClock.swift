import AppKit
import Collaboration
import SwiftUI

/// Where the lock screen puts things, taken from macOS itself. Fractions are of the screen's
/// height; points are points on a full-size screen.
enum LockScreenLayout {
    static let dateSize: CGFloat = 0.028
    static let dateBaseline: CGFloat = 0.09
    static let timeSize: CGFloat = 0.14
    /// Below the date's baseline, in date sizes.
    static let timeBaseline: CGFloat = 4.3
    /// The line under the name ("Touch ID or Enter Password"), up from the bottom.
    static let hintBaseline: CGFloat = 0.06
    static let nameAboveHint: CGFloat = 30
    static let nameSize: CGFloat = 15
    static let hintSize: CGFloat = 13
    static let pictureDiameter: CGFloat = 70
    /// Middle of the picture above the name's baseline.
    static let pictureAboveName: CGFloat = 58
}

/// The clock you picked for your lock screen (System Settings › Wallpaper › Clock Appearance):
/// its typeface, weight and 12- or 24-hour time, and Apple's own glass digits to draw it with.
///
/// Both come from LoginUIKit, the private framework the lock screen is made of. Everything is
/// looked up by name and checked first; where something's missing, the stand-ins below are used.
@MainActor
final class LockScreenClock {
    static let shared = LockScreenClock()

    struct Style: Equatable {
        var fontName: String
        var weight: Double
        var twentyFourHour: Bool
    }

    private let available: Bool
    private let userID: String?
    private var cached: (style: Style, read: Date)?

    private init() {
        available = dlopen("/System/Library/PrivateFrameworks/LoginUIKit.framework/LoginUIKit", RTLD_LAZY) != nil
        userID = CBUserIdentity(posixUID: getuid(), authority: .default())?.uuidString
    }

    /// Your clock's style, read again every minute in case it's been changed.
    var style: Style {
        if let cached, Date().timeIntervalSince(cached.read) < 60 { return cached.style }
        let style = readStyle() ?? Style(fontName: ".SFSoftNumeric-Semibold", weight: 600, twentyFourHour: Self.systemUses24Hours)
        cached = (style, Date())
        return style
    }

    private func readStyle() -> Style? {
        guard available, let userID, let manager = NSClassFromString("LUIClockSettingsManager") as? NSObject.Type else { return nil }
        let shared = NSSelectorFromString("sharedClockSettingsManager"), lookUp = NSSelectorFromString("clockSettingsForUserWithGUID:")
        guard manager.responds(to: shared), let instance = manager.perform(shared)?.takeUnretainedValue() as? NSObject,
              instance.responds(to: lookUp), let settings = instance.perform(lookUp, with: userID)?.takeUnretainedValue() as? NSObject
        else { return nil }
        for key in ["bigClockFontName", "bigClockFontWeight", "shows24HourTime"] where !settings.responds(to: NSSelectorFromString(key)) { return nil }
        guard let name = settings.value(forKey: "bigClockFontName") as? String, !name.isEmpty else { return nil }
        return Style(fontName: name, weight: (settings.value(forKey: "bigClockFontWeight") as? NSNumber)?.doubleValue ?? 400,
                     twentyFourHour: (settings.value(forKey: "shows24HourTime") as? NSNumber)?.boolValue ?? Self.systemUses24Hours)
    }

    private static var systemUses24Hours: Bool {
        !(DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
    }

    /// Apple's glass digits, or nil if this macOS doesn't have them.
    func makeGlassDigits() -> NSTextField? {
        guard available, let kind = NSClassFromString("LoginUIKit.LUI2GlassTextView") as? NSTextField.Type else { return nil }
        for name in ["setDate:", "setShows24HourTime:", "setDisplayFont:size:weight:"] where !kind.instancesRespond(to: NSSelectorFromString(name)) { return nil }
        return kind.init(frame: .zero)
    }

    static func configure(_ digits: NSTextField, style: Style, size: CGFloat, date: Date) {
        typealias SetFont = @convention(c) (NSObject, Selector, NSString, Double, Double) -> Void
        let setFont = NSSelectorFromString("setDisplayFont:size:weight:")
        unsafeBitCast(digits.method(for: setFont), to: SetFont.self)(digits, setFont, style.fontName as NSString, size, style.weight)
        typealias SetFlag = @convention(c) (NSObject, Selector, Bool) -> Void
        let setHours = NSSelectorFromString("setShows24HourTime:")
        unsafeBitCast(digits.method(for: setHours), to: SetFlag.self)(digits, setHours, style.twentyFourHour)
        digits.perform(NSSelectorFromString("setDate:"), with: date)
    }

    /// The time as the lock screen writes it: no AM or PM.
    static func text(_ date: Date, twentyFourHour: Bool) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        return String(format: "%d:%02d", twentyFourHour ? hour : (hour + 11) % 12 + 1, parts.minute ?? 0)
    }
}

/// The lock screen's big time, centered across the space it's given with its baseline at `baseline`.
struct LockScreenTime: View {
    var date: Date
    var baseline: CGFloat
    var size: CGFloat
    var style: LockScreenClock.Style
    /// Draws plain digits in `ink` instead of glass: for the pale posters, and pictures of the view.
    var plain: Color?

    var body: some View {
        if let plain {
            Text(LockScreenClock.text(date, twentyFourHour: style.twentyFourHour))
                .font(Font(Self.font(style, size: size) as CTFont))
                .foregroundStyle(plain)
                .fixedSize()
                .alignmentGuide(.top) { $0[.firstTextBaseline] - baseline }
        } else {
            GlassDigits(date: date, baseline: baseline, size: size, style: style)
        }
    }

    /// The clock's typeface. System faces can't be asked for by name, so it's borrowed from Apple's
    /// digits; the soft rounded system face stands in without them.
    static func font(_ style: LockScreenClock.Style, size: CGFloat) -> NSFont {
        if let digits = LockScreenClock.shared.makeGlassDigits() {
            LockScreenClock.configure(digits, style: style, size: size, date: Date())
            if let font = digits.font, font.pointSize > 1 { return font }
        }
        let system = NSFont.systemFont(ofSize: size, weight: .semibold)
        return system.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? system
    }
}

private struct GlassDigits: NSViewRepresentable {
    var date: Date
    var baseline: CGFloat
    var size: CGFloat
    var style: LockScreenClock.Style

    func makeNSView(context: Context) -> Holder { Holder() }
    func updateNSView(_ view: Holder, context: Context) { view.show(date, baseline: baseline, size: size, style: style) }

    @MainActor
    final class Holder: NSView {
        private let digits: NSTextField
        private let glass: Bool
        private var shown: (text: String, baseline: CGFloat, size: CGFloat, style: LockScreenClock.Style)?

        init() {
            let apple = LockScreenClock.shared.makeGlassDigits()
            glass = apple != nil
            digits = apple ?? NSTextField(labelWithString: "")
            super.init(frame: .zero)
            addSubview(digits)
        }

        required init?(coder: NSCoder) { fatalError("GlassDigits does not support NSCoder") }

        override var isFlipped: Bool { true }

        func show(_ date: Date, baseline: CGFloat, size: CGFloat, style: LockScreenClock.Style) {
            let text = LockScreenClock.text(date, twentyFourHour: style.twentyFourHour)
            if let shown, shown == (text, baseline, size, style) { return }
            shown = (text, baseline, size, style)
            if glass {
                LockScreenClock.configure(digits, style: style, size: size, date: date)
            } else {
                digits.stringValue = text
                digits.font = LockScreenTime.font(style, size: size)
                digits.textColor = .white.withAlphaComponent(0.85)
            }
            needsLayout = true
        }

        override func layout() {
            super.layout()
            guard let shown else { return }
            let fitting = digits.fittingSize
            digits.frame = CGRect(x: (bounds.width - fitting.width) / 2, y: shown.baseline - digits.firstBaselineOffsetFromTop,
                                  width: fitting.width, height: fitting.height)
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
