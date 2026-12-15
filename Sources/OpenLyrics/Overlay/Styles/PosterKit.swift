import CoreText
import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// Poster tuning. The poster styles draw a whole page (their own background, type and colors)
/// on a card; lengths are fractions of the card's width.
enum PosterConfig {
    /// Seconds a poster's words take to fade from one song to the next. Sane range: 0.2–0.8.
    static let wordsFade: TimeInterval = 0.4
    /// Card height over width: a little wider than 16:10.
    static let aspect: CGFloat = 0.62
    /// Base sizes per card width: the card is this many base sizes wide.
    static let widthInBase: CGFloat = 16
    /// Corner radius, as a fraction of the width.
    static let corner: CGFloat = 0.028
}

/// The card a poster draws on: its own background, clipped to a rounded rectangle. Given a
/// height too, it's the whole screen instead: edge to edge, no corners and no shadow.
struct PosterCard<Background: View, Content: View>: View {
    var width: CGFloat
    var height: CGFloat? = nil
    @ViewBuilder var background: (CGSize) -> Background
    @ViewBuilder var content: (CGSize) -> Content

    var body: some View {
        let size = CGSize(width: width, height: height ?? width * PosterConfig.aspect)
        let bleed = height != nil
        ZStack(alignment: .topLeading) {
            background(size)
            content(size)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .modifier(CardEdge(width: bleed ? nil : width))
    }
}

/// A card's rounded corners and shadow. A page that fills the screen has neither, and flattening
/// it for them would cost a pass over every pixel, every frame.
private struct CardEdge: ViewModifier {
    var width: CGFloat?

    func body(content: Content) -> some View {
        if let width {
            content
                .clipShape(RoundedRectangle(cornerRadius: width * PosterConfig.corner, style: .continuous))
                // One shadow for the card, not one under every word.
                .compositingGroup()
                .shadow(color: .black.opacity(0.35), radius: width * 0.02, y: width * 0.008)
        } else {
            content.clipped()
        }
    }
}

/// Motion blur along one direction: copies of the view spread along the streak, under one soft
/// blur that joins them up, the way a moving thing smears across a camera's exposure.
struct StreakBlur: ViewModifier {
    /// Length of the streak, in points.
    var length: CGFloat
    /// Its direction; zero is horizontal, 90° vertical.
    var angle: Angle = .degrees(90)
    /// Blur across the streak, in points.
    var across: CGFloat = 0.6
    /// Most copies; fewer for big views.
    var copies: Int = 12

    func body(content: Content) -> some View {
        if length < 0.75 {
            content
        } else {
            let count = min(copies, max(2, Int((length / max(across * 2.5, 1)).rounded(.up))))
            let step = length / CGFloat(count - 1)
            let dx = CGFloat(cos(angle.radians)) * step, dy = CGFloat(sin(angle.radians)) * step
            // Where every copy overlaps, it adds up to nearly solid; thin parts stay faint.
            let alpha = 1 - pow(0.12, 1 / Double(count))
            ZStack {
                ForEach(0..<count, id: \.self) { index in
                    let shift = CGFloat(index) - CGFloat(count - 1) / 2
                    content.offset(x: dx * shift, y: dy * shift).opacity(alpha)
                }
            }
            .blur(radius: max(across, step * 0.55))
        }
    }
}

extension View {
    func streakBlur(_ length: CGFloat, angle: Angle = .degrees(90), across: CGFloat = 0.6, copies: Int = 12) -> some View {
        modifier(StreakBlur(length: length, angle: angle, across: across, copies: copies))
    }
}

/// The typefaces the posters use, for SwiftUI and for measuring with CoreText. Each poster keeps
/// its own type whatever the Font setting says, the way the phone screens keep Apple's.
enum PosterFont: Hashable, Sendable {
    /// Heavy geometric sans with a one-storey "a".
    case geometric
    /// Book serif for the page of prose, upright or italic.
    case serif, serifItalic
    /// The system sans at a heavy weight.
    case heavy, black

    func font(size: CGFloat) -> Font {
        switch self {
        case .geometric: .custom("Futura-Bold", fixedSize: size)
        case .serif: .custom("Georgia", fixedSize: size)
        case .serifItalic: .custom("Georgia-Italic", fixedSize: size)
        case .heavy: .system(size: size, weight: .heavy)
        case .black: .system(size: size, weight: .black)
        }
    }

    func ctFont(size: CGFloat) -> CTFont {
        switch self {
        case .geometric: CTFontCreateWithName("Futura-Bold" as CFString, size, nil)
        case .serif: CTFontCreateWithName("Georgia" as CFString, size, nil)
        case .serifItalic: CTFontCreateWithName("Georgia-Italic" as CFString, size, nil)
        #if canImport(AppKit)
        case .heavy: NSFont.systemFont(ofSize: size, weight: .heavy) as CTFont
        case .black: NSFont.systemFont(ofSize: size, weight: .black) as CTFont
        #else
        case .heavy: UIFont.systemFont(ofSize: size, weight: .heavy) as CTFont
        case .black: UIFont.systemFont(ofSize: size, weight: .black) as CTFont
        #endif
        }
    }

    /// How wide `text` sets at `size`. Measured at a reference size and scaled, so the cache
    /// holds one entry per word however the size changes.
    func width(_ text: String, size: CGFloat) -> CGFloat {
        PosterMeasure.shared.width(text, font: self) * size / PosterMeasure.reference
    }

    /// Height above the baseline to the top of a line of text, per point of size: a Text's frame
    /// starts this far above its baseline.
    var ascent: CGFloat { PosterMeasure.shared.metrics(self).ascent }
    var descent: CGFloat { PosterMeasure.shared.metrics(self).descent }
}

/// Remembers word widths: the posters lay out every frame and words repeat.
final class PosterMeasure: @unchecked Sendable {
    static let shared = PosterMeasure()
    static let reference: CGFloat = 100

    private let lock = NSLock()
    private var widths: [Key: CGFloat] = [:]
    private var fonts: [PosterFont: CTFont] = [:]

    private struct Key: Hashable {
        var text: String
        var font: PosterFont
    }

    func metrics(_ font: PosterFont) -> (ascent: CGFloat, descent: CGFloat) {
        lock.withLock {
            let ctFont = fonts[font] ?? font.ctFont(size: Self.reference)
            fonts[font] = ctFont
            return (CTFontGetAscent(ctFont) / Self.reference, CTFontGetDescent(ctFont) / Self.reference)
        }
    }

    func width(_ text: String, font: PosterFont) -> CGFloat {
        lock.withLock {
            let key = Key(text: text, font: font)
            if let width = widths[key] { return width }
            let ctFont = fonts[font] ?? font.ctFont(size: Self.reference)
            fonts[font] = ctFont
            let string = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): ctFont])
            let width = CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(string), nil, nil, nil))
            if widths.count > 4000 { widths.removeAll() }
            widths[key] = width
            return width
        }
    }
}

/// Small shared pieces of the posters' timing.
enum PosterTiming {
    /// Index of the last start at or before `time`, or -1.
    static func current(_ starts: [TimeInterval], at time: TimeInterval) -> Int {
        var low = 0, high = starts.count - 1, found = -1
        while low <= high {
            let middle = (low + high) / 2
            if starts[middle] <= time { found = middle; low = middle + 1 } else { high = middle - 1 }
        }
        return found
    }

    /// Ease-out cubic over `duration`.
    static func easeOut(_ t: TimeInterval, _ duration: TimeInterval) -> Double {
        guard t > 0 else { return 0 }
        guard t < duration else { return 1 }
        let x = 1 - t / duration
        return 1 - x * x * x
    }

    /// Splits a run of words into phrases of at most `most` words, as even as possible, breaking
    /// after a comma when one falls near an even break.
    static func phrases(_ count: Int, most: Int, texts: [String]) -> [Range<Int>] {
        guard count > most else { return count > 0 ? [0..<count] : [] }
        let pieces = Int((Double(count) / Double(most)).rounded(.up))
        var ranges: [Range<Int>] = []
        var from = 0
        for piece in 1..<pieces {
            var cut = Int((Double(count * piece) / Double(pieces)).rounded())
            // A comma just before or after the even break wins.
            for candidate in [cut, cut - 1, cut + 1] where candidate > from && candidate < count
                && texts[candidate - 1].hasSuffix(",") && candidate - from <= most {
                cut = candidate
                break
            }
            cut = min(max(cut, from + 1), count - 1)
            ranges.append(from..<cut)
            from = cut
        }
        ranges.append(from..<count)
        return ranges
    }

    /// A stable 0…1 value for `index` and `salt`.
    static func random(_ index: Int, _ salt: UInt64) -> Double {
        (Motion.jitter(UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9 &+ salt) + 1) / 2
    }
}

extension Color {
    /// A color from a 0xRRGGBB literal.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// Mixes two colors, for words changing color as they move.
struct PosterRGB: Sendable {
    var r: Double, g: Double, b: Double

    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    func mixed(with other: PosterRGB, _ amount: Double) -> PosterRGB {
        let f = Motion.clamp(amount)
        return PosterRGB(r: r + (other.r - r) * f, g: g + (other.g - g) * f, b: b + (other.b - b) * f)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
}
