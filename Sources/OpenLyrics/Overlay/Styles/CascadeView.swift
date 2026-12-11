import CoreText
import SwiftUI

/// Cascade tuning. Sizes are fractions of the card width; offsets of the sung word's size.
enum CascadeConfig {
    /// The sung word's size. Sane range: 0.12–0.19.
    static let wordSize: CGFloat = 0.155
    /// Where the sung word starts, across the card.
    static let left: CGFloat = 0.29
    /// Its baseline, down the card (fraction of the height).
    static let baseline: CGFloat = 0.63
    /// Widest a sung word may be before it's set smaller.
    static let maxWidth: CGFloat = 0.62
    /// The next word waits this long after the old one starts falling, then grows into place.
    static let riseDelay: TimeInterval = 0.05
    static let riseDuration: TimeInterval = 0.27
    /// The old word's fall: quick.
    static let fallDuration: TimeInterval = 0.12
    /// How long the falling word's smear reaches back, and how many copies draw it.
    static let shutter: TimeInterval = 0.055
    static let fallSamples = 22
    /// Words waiting above the sung one.
    static let queued = 4

    /// Size by place in the queue: 0 is the sung word, 1 the next, and so on.
    static let scale: [(Double, Double)] = [(0, 1), (1, 0.3), (2, 0.18), (3, 0.105), (4, 0.062), (5, 0.035)]
    /// Baseline by place, in sung-word sizes above the sung word's baseline.
    static let rise: [(Double, Double)] = [(0, 0), (1, 0.86), (2, 1.03), (3, 1.16), (4, 1.25), (5, 1.31)]
    /// Left edge by place, in sung-word sizes from the sung word's: words take turns on the left
    /// and right of the stair, the two sides closing in further up.
    static let leftmost: [(Double, Double)] = [(0, 0), (1, 0.02), (2, 0.55), (3, 0.78), (4, 0.9), (5, 0.95)]
    static let rightmost: [(Double, Double)] = [(0, 0), (1, 1.0), (2, 1.1), (3, 1.08), (4, 1.05), (5, 1.03)]
}

/// The "Cascade" posters: the sung word big and bright, the next few waiting in a little stair
/// above it, each smaller and further off. When a word is done it drops out of sight with a
/// streak of motion blur, and the next grows down into its place, changing color as it comes.
struct CascadeView: View {
    enum Theme {
        /// Lime on royal blue.
        case blue
        /// Lavender white on black, the queue in mint.
        case night

        var background: (center: UInt32, edge: UInt32) {
            switch self {
            case .blue: (0x2C25BE, 0x1F1A92)
            case .night: (0x07070D, 0x020205)
            }
        }

        var sung: PosterRGB {
            switch self {
            case .blue: PosterRGB(0xC8F23C)
            case .night: PosterRGB(0xDCE2FD)
            }
        }

        var queued: PosterRGB {
            switch self {
            case .blue: PosterRGB(0x45C3F2)
            case .night: PosterRGB(0xA6E2D6)
            }
        }
    }

    var entries: [LensLayout.Entry]
    var starts: [TimeInterval]
    var time: TimeInterval
    var theme: Theme
    var width: CGFloat
    /// The screen's height when it fills the screen; nil for a card.
    var height: CGFloat? = nil

    private struct Placed: Identifiable {
        var id: Int
        var text: String
        var size: CGFloat
        var scale: CGFloat
        var x: CGFloat
        var baseline: CGFloat
        var color: Color
        /// 0 while still; up to 1 as it falls.
        var fall: Double
        /// Tilt while growing into place, in degrees.
        var tilt: Double = 0
    }

    var body: some View {
        PosterCard(width: width, height: height) { size in
            let colors = theme.background
            RadialGradient(colors: [Color(hex: colors.center), Color(hex: colors.edge)], center: UnitPoint(x: 0.5, y: 0.45),
                           startRadius: 0, endRadius: size.width * 0.62)
        } content: { size in
            let words = placed(in: size)
            ZStack(alignment: .topLeading) {
                sparks(in: size)
                ForEach(words) { word in
                    wordView(word)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }

    @ViewBuilder
    private func wordView(_ word: Placed) -> some View {
        let ascent = PosterFont.geometric.ascent * word.size
        let text = Text(word.text)
            .font(PosterFont.geometric.font(size: word.size))
            .foregroundStyle(word.color)
            .fixedSize()
        if word.fall > 0 {
            // Falling toward the viewer: down, wider and fading, smeared along its path — the
            // word as it was over the last few hundredths of a second, like a camera's exposure.
            // Drawn in one canvas from a single laid-out copy of the word, which is far lighter
            // than a view per sample.
            let samples = CascadeConfig.fallSamples
            let alpha = 1 - pow(0.1, 1 / Double(samples))
            Canvas { context, _ in
                let resolved = context.resolve(Text(word.text).font(PosterFont.geometric.font(size: word.size)).foregroundColor(word.color))
                context.addFilter(.blur(radius: word.size * 0.02))
                context.drawLayer { layer in
                    for sample in 0..<samples {
                        let f = max(0, word.fall - CascadeConfig.shutter / CascadeConfig.fallDuration * Double(sample) / Double(samples - 1))
                        let drop = word.size * CGFloat(0.5 * f + 2.6 * f * f)
                        var copy = layer
                        copy.opacity = alpha * (1 - pow(f, 1.6))
                        copy.translateBy(x: word.x, y: word.baseline - ascent + drop)
                        copy.scaleBy(x: 1 + 0.45 * CGFloat(f), y: 1 + 0.25 * CGFloat(f))
                        copy.draw(resolved, at: .zero, anchor: .topLeading)
                    }
                }
            }
            .allowsHitTesting(false)
        } else {
            text
                .scaleEffect(word.scale, anchor: .topLeading)
                .rotationEffect(.degrees(word.tilt), anchor: .bottomLeading)
                .offset(x: word.x, y: word.baseline - ascent * word.scale)
        }
    }

    /// How far the queue has moved on: one step per started word, each eased in as the word
    /// grows into place. -1 before the first word.
    private func progress(at time: TimeInterval) -> Double {
        let last = PosterTiming.current(starts, at: time)
        guard last >= 0 else { return -1 }
        var total = Double(last + 1)
        var index = last
        while index >= 0, time - starts[index] < CascadeConfig.riseDelay + CascadeConfig.riseDuration {
            total -= 1 - PosterTiming.easeOut(time - starts[index] - CascadeConfig.riseDelay, CascadeConfig.riseDuration)
            index -= 1
        }
        return total - 1
    }

    private func placed(in size: CGSize) -> [Placed] {
        guard !entries.isEmpty else { return [] }
        let step = progress(at: time)
        let current = PosterTiming.current(starts, at: time)
        let base = size.width * CascadeConfig.wordSize
        let left = size.width * CascadeConfig.left
        let baseline = size.height * CascadeConfig.baseline
        let widest = size.width * CascadeConfig.maxWidth
        var words: [Placed] = []
        let first = max(0, current - 1)
        let last = min(entries.count - 1, max(current, 0) + CascadeConfig.queued + 1)
        guard first <= last else { return [] }
        for index in first...last {
            let text = entries[index].word.text
            // A long word is set smaller so it fits.
            let natural = PosterFont.geometric.width(text, size: base)
            let fontSize = natural > widest ? base * widest / natural : base
            // When the next word starts, this one falls.
            let next = index + 1 < starts.count ? starts[index + 1] : .infinity
            let fall = Motion.clamp((time - next) / CascadeConfig.fallDuration)
            if time >= next {
                guard fall < 1 else { continue }
                words.append(Placed(id: index, text: text, size: fontSize, scale: 1, x: left, baseline: baseline,
                                    color: theme.sung.color, fall: max(fall, 0.001)))
                continue
            }
            let place = Double(index) - step
            guard place < Double(CascadeConfig.queued) + 0.999 else { continue }
            let p = max(place, 0)
            let scale = Motion.curve(p, CascadeConfig.scale)
            // Words alternate sides of the stair, so neighbors never sit on top of each other.
            let spot = index % 2 == 0 ? 0.0 : 1.0
            let edge = Motion.curve(p, CascadeConfig.leftmost)
                + (Motion.curve(p, CascadeConfig.rightmost) - Motion.curve(p, CascadeConfig.leftmost)) * spot
            let rise = Motion.curve(p, CascadeConfig.rise)
            // A queued word is drawn at its own size scaled down, so a long word that will be set
            // smaller is already smaller in the queue.
            let color = theme.queued.mixed(with: theme.sung, Motion.clamp(1 - p))
            // Fade in at the top of the stair.
            let fadeIn = Motion.clamp(Double(CascadeConfig.queued) + 1 - place)
            words.append(Placed(id: index, text: text, size: fontSize, scale: CGFloat(scale), x: left + base * CGFloat(edge),
                                baseline: baseline - base * CGFloat(rise), color: color.color.opacity(fadeIn), fall: 0,
                                // A slight swing as it comes down into place.
                                tilt: place > 0 && place < 1 ? 5 * sin(.pi * place) : 0))
        }
        // The falling word sits behind the rest.
        return words.sorted { ($0.fall > 0 ? 0 : 1, -$0.id) < ($1.fall > 0 ? 0 : 1, -$1.id) }
    }

    /// A few thin sparks thrown off each time a word falls, drifting away as they fade.
    private func sparks(in size: CGSize) -> some View {
        let current = PosterTiming.current(starts, at: time)
        return Canvas { context, _ in
            for index in max(0, current - 1)...max(0, current) where index < starts.count && index > 0 {
                let age = time - starts[index]
                guard age >= 0, age < 0.7 else { continue }
                let fade = 1 - age / 0.7
                for spark in 0..<9 {
                    let r = { (salt: UInt64) in PosterTiming.random(index * 31 + spark, salt) }
                    let start = CGPoint(x: size.width * (CascadeConfig.left + 0.05 + 0.6 * r(1)),
                                        y: size.height * (CascadeConfig.baseline - 0.25 + 0.45 * r(2)))
                    let angle = (r(3) - 0.5) * 1.4 + (r(4) > 0.5 ? .pi / 2 : 0)
                    let speed = size.width * (0.05 + 0.08 * r(5))
                    let length = size.width * (0.012 + 0.03 * r(6))
                    let drift = CGPoint(x: start.x + CGFloat(cos(angle)) * speed * age, y: start.y + (CGFloat(sin(angle)) * speed + size.width * 0.04) * age)
                    var path = Path()
                    path.move(to: drift)
                    path.addLine(to: CGPoint(x: drift.x + CGFloat(cos(angle)) * length, y: drift.y + CGFloat(sin(angle)) * length))
                    context.stroke(path, with: .color(.white.opacity(0.32 * fade * (0.4 + 0.6 * r(7)))), lineWidth: max(1, size.width * 0.0016))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }
}
