import SwiftUI

/// How a style bends the plane its words are laid out on. Lengths are in multiples of the base
/// font size, from the middle.
enum Warp: Equatable, Sendable {
    /// A fisheye lens: the middle magnified `zoom` times, everything squeezed and curved toward an
    /// ellipse with these half axes, which nothing ever crosses.
    case fisheye(halfWidth: Double, halfHeight: Double, zoom: Double)
    /// A ribbon rippling sideways through the words.
    case wave(height: Double, length: Double, phase: Double)

    func apply(_ p: CGPoint) -> CGPoint {
        switch self {
        case .fisheye(let a, let b, let zoom):
            let r = hypot(p.x / a, p.y / b)
            guard r > 1e-6 else { return p }
            // Slope `zoom` in the middle, leveling off at the rim.
            let bent = atan(r * zoom * .pi / 2) * 2 / .pi
            return CGPoint(x: p.x * bent / r, y: p.y * bent / r)
        case .wave(let height, let length, let phase):
            return CGPoint(x: p.x, y: p.y + height * sin(p.x / length * 2 * .pi + phase))
        }
    }

    /// How much things near `p` are magnified, for icons, which can't be bent.
    func magnification(at p: CGPoint) -> Double {
        let step = 0.05
        let left = apply(CGPoint(x: p.x - step, y: p.y)), right = apply(CGPoint(x: p.x + step, y: p.y))
        let up = apply(CGPoint(x: p.x, y: p.y - step)), down = apply(CGPoint(x: p.x, y: p.y + step))
        return (hypot(right.x - left.x, right.y - left.y) * hypot(down.x - up.x, down.y - up.y)).squareRoot() / (2 * step)
    }
}

/// Draws placed words with their letters themselves bent by a warp: every outline point goes
/// through it, so letters curve, swell and squeeze rather than whole words being scaled. All in one
/// `Canvas`, so a frame is a single layer.
struct WarpedWordsView: View {
    var words: [PlacedWord]
    var warp: Warp
    var colors: LyricColors
    var baseSize: CGFloat
    var beat: Beat

    /// Pieces a straight edge is cut into before bending. Sane range: 3–12.
    private static let edgePieces = 4
    private static let boxPieces = 18

    var body: some View {
        Canvas { context, size in
            let origin = CGPoint(x: size.width / 2, y: size.height / 2)
            // Dimmest first, so the sung word ends up on top.
            for word in words.sorted(by: { ($0.boxed, $0.opacity) < ($1.boxed, $1.opacity) }) where word.opacity > 0.01 {
                var layer = context
                layer.opacity = word.opacity
                draw(word, in: &layer, origin: origin)
            }
        }
        .scaleEffect(1 + 0.022 * beat.pulse)
        .offset(y: -baseSize * 0.035 * beat.hop)
        .allowsHitTesting(false)
    }

    private func draw(_ word: PlacedWord, in context: inout GraphicsContext, origin: CGPoint) {
        let outline = GlyphOutlines.outline(for: word.text)
        let own = colors.resolved(slot: word.colorSlot)
        func bend(_ local: CGPoint) -> CGPoint {
            let p = warp.apply(CGPoint(x: word.x + local.x * word.scale, y: word.y + local.y * word.scale))
            return CGPoint(x: origin.x + p.x * baseSize, y: origin.y + p.y * baseSize)
        }

        if word.boxed > 0.01 {
            let half = outline.width / 2 + 0.14
            var box = context
            box.opacity *= word.boxed
            let dark = PaletteColor(red: 0.08, green: 0.04, blue: 0.08)
            let left = bend(CGPoint(x: -half, y: 0)), right = bend(CGPoint(x: half, y: 0))
            func shading(_ start: PaletteColor, _ end: PaletteColor) -> GraphicsContext.Shading {
                .linearGradient(Gradient(colors: [start.color, end.color]), startPoint: left, endPoint: right)
            }
            box.fill(rectangle(from: -half, to: half, bend: bend),
                     with: shading(own.highlight.mixed(with: dark, 0.16), own.highlightEnd.mixed(with: dark, 0.16)))
            if word.fill > 0 {
                box.fill(rectangle(from: -half, to: -half + 2 * half * word.fill, bend: bend), with: shading(own.highlight, own.highlightEnd))
            }
        }

        let path = bent(outline, bend: bend)
        let text = own.text(boxed: word.boxed, faded: word.faded)
        if text.start == text.end {
            context.fill(path, with: .color(text.start.color))
        } else {
            let bounds = path.boundingRect
            context.fill(path, with: .linearGradient(Gradient(colors: [text.start.color, text.end.color]),
                                                     startPoint: bounds.origin, endPoint: CGPoint(x: bounds.maxX, y: bounds.maxY)))
        }
        if let icon = word.icon { draw(icon, beside: word, width: outline.width, color: own.highlight.color, in: &context, origin: origin) }
    }

    private func draw(_ icon: WordIcon, beside word: PlacedWord, width: Double, color: Color, in context: inout GraphicsContext, origin: CGPoint) {
        let motion = IconMotionState(icon.motion, age: max(0, word.age))
        let side = (width / 2 + 0.95) * word.scale * (word.iconLeading ? -1 : 1)
        let flat = CGPoint(x: word.x + side, y: word.y)
        let at = warp.apply(flat)
        let pop = Motion.backOut(word.age, duration: 0.38, overshoot: 2.6) * motion.scale * (1 + 0.12 * beat.pulse)
        let size = baseSize * 0.8 * word.scale * warp.magnification(at: flat) * pop
        guard size > 0.5 else { return }
        var item = context
        item.opacity *= Motion.clamp(word.age / 0.08)
        item.translateBy(x: origin.x + at.x * baseSize, y: origin.y + at.y * baseSize + (motion.lift - 0.07 * beat.hop) * size)
        item.rotate(by: .degrees(motion.rotation))
        // Resolved at one size and scaled, as the word chips do.
        let reference = baseSize * ChipConfig.renderScale
        item.scaleBy(x: size / reference, y: size / reference)
        if icon.isEmoji {
            item.draw(Text(icon.symbol).font(.system(size: reference * 0.92)), at: .zero)
        } else {
            item.draw(Text(Image(systemName: icon.symbol)).font(.system(size: reference, weight: .bold)).foregroundStyle(color), at: .zero)
        }
    }

    private func bent(_ outline: GlyphOutline, bend: (CGPoint) -> CGPoint) -> Path {
        var path = Path()
        var current = CGPoint.zero, start = CGPoint.zero
        func line(to end: CGPoint) {
            for piece in 1...Self.edgePieces {
                let t = Double(piece) / Double(Self.edgePieces)
                path.addLine(to: bend(CGPoint(x: current.x + (end.x - current.x) * t, y: current.y + (end.y - current.y) * t)))
            }
        }
        for element in outline.elements {
            switch element {
            case .move(let p):
                path.move(to: bend(p))
                current = p
                start = p
            case .line(let p):
                line(to: p)
                current = p
            case .quad(let control, let p):
                path.addQuadCurve(to: bend(p), control: bend(control))
                current = p
            case .cubic(let first, let second, let p):
                path.addCurve(to: bend(p), control1: bend(first), control2: bend(second))
                current = p
            case .close:
                // The closing edge bends too.
                if current != start { line(to: start) }
                path.closeSubpath()
                current = start
            }
        }
        return path
    }

    /// The highlight box between two sideways positions, its edges following the warp.
    private func rectangle(from left: Double, to right: Double, bend: (CGPoint) -> CGPoint) -> Path {
        let top = -0.55, bottom = 0.58
        let steps = (0...Self.boxPieces).map { Double($0) / Double(Self.boxPieces) }
        var path = Path()
        path.addLines(steps.map { bend(CGPoint(x: left + (right - left) * $0, y: top)) }
            + steps.map { bend(CGPoint(x: right, y: top + (bottom - top) * $0)) }
            + steps.map { bend(CGPoint(x: right + (left - right) * $0, y: bottom)) }
            + steps.map { bend(CGPoint(x: left, y: bottom + (top - bottom) * $0)) })
        path.closeSubpath()
        return path
    }
}
