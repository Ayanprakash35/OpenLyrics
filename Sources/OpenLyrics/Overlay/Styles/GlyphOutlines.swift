import CoreText
import Foundation
import os

/// A word's letter shapes as plain points, at a font size of 1, centered on the middle of the
/// capitals, y down. Drawn from points rather than as text so a style can bend them.
struct GlyphOutline: Sendable {
    enum Element: Sendable {
        case move(CGPoint)
        case line(CGPoint)
        case quad(CGPoint, CGPoint)
        case cubic(CGPoint, CGPoint, CGPoint)
        case close
    }

    var elements: [Element]
    var width: Double
}

/// Outlines by word. Shaping happens once per word, with the system's fallback fonts, so every
/// script works; only moving the points is left for each frame.
enum GlyphOutlines {
    /// Words kept; a song rarely has 500 different ones.
    private static let capacity = 2000
    private static let cache = OSAllocatedUnfairLock<[String: GlyphOutline]>(initialState: [:])

    static func outline(for text: String) -> GlyphOutline {
        if let known = cache.withLock({ $0[text] }) { return known }
        let made = make(text)
        cache.withLock { cache in
            if cache.count >= capacity { cache.removeAll() }
            cache[text] = made
        }
        return made
    }

    private static func make(_ text: String) -> GlyphOutline {
        let size: CGFloat = 100
        guard let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil) else {
            return GlyphOutline(elements: [], width: 0)
        }
        let attributed = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let line = CTLineCreateWithAttributedString(attributed)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        let middle = CTFontGetCapHeight(font) / 2
        var elements: [GlyphOutline.Element] = []
        func point(_ p: CGPoint, _ offset: CGPoint) -> CGPoint {
            CGPoint(x: (p.x + offset.x - width / 2) / size, y: -(p.y + offset.y - middle) / size)
        }
        for case let run as CTRun in CTLineGetGlyphRuns(line) as NSArray {
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard let value = attributes[kCTFontAttributeName as String] else { continue }
            let runFont = value as! CTFont
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for (glyph, position) in zip(glyphs, positions) {
                guard let path = CTFontCreatePathForGlyph(runFont, glyph, nil) else { continue }
                path.applyWithBlock { pointer in
                    let element = pointer.pointee, p = element.points
                    switch element.type {
                    case .moveToPoint: elements.append(.move(point(p[0], position)))
                    case .addLineToPoint: elements.append(.line(point(p[0], position)))
                    case .addQuadCurveToPoint: elements.append(.quad(point(p[0], position), point(p[1], position)))
                    case .addCurveToPoint: elements.append(.cubic(point(p[0], position), point(p[1], position), point(p[2], position)))
                    case .closeSubpath: elements.append(.close)
                    @unknown default: break
                    }
                }
            }
        }
        return GlyphOutline(elements: elements, width: width / size)
    }
}
