import SwiftUI

/// Billboard tuning. Sizes are fractions of the card width.
enum BillboardConfig {
    /// Most words on the card at once; longer lines split into parts. Sane range: 5–10.
    static let blockWords = 8
    /// Most words in a phrase. Each phrase starts its own row; earlier phrases turn blue.
    static let phraseWords = 4
    /// Biggest type, for a block of a word or two.
    static let largest: CGFloat = 0.25
    /// The block must fit in this much of the card.
    static let fitWidth: CGFloat = 0.84
    static let fitHeight: CGFloat = 0.8
    /// Row height over type size.
    static let leading: CGFloat = 1.0
    /// The slant, as a shear.
    static let slant: CGFloat = 0.2
    /// A new word's pop, and the block re-centring around it.
    static let pop: TimeInterval = 0.24
    static let settle: TimeInterval = 0.12
    /// A finished block's words leave one after another.
    static let leave: TimeInterval = 0.22
    static let leaveStagger: TimeInterval = 0.035
    /// A block lingers this long after its last word when the next is a while off.
    static let linger: TimeInterval = 2.5

    static let newest = PosterRGB(0xF2568E)
    static let sung = PosterRGB(0xE4E4FF)
    static let earlier = PosterRGB(0x5BB0F5)
}

/// The song in blocks: a line (or part of a long one) at a time, set as big as it'll go.
struct BillboardScript: Sendable {
    struct Block: Sendable {
        var words: [LyricWord]
        /// Each word's phrase.
        var phrase: [Int]
        /// When each phrase's first word starts.
        var phraseStarts: [TimeInterval]
        var start: TimeInterval
        var end: TimeInterval
        /// Type size, a fraction of the card width.
        var type: CGFloat
        /// Each word's row and width, at that size.
        var row: [Int]
        var widths: [CGFloat]
        var space: CGFloat
    }

    var blocks: [Block] = []
    var starts: [TimeInterval] = []

    static let empty = BillboardScript()

    private init() {}

    init(lyrics: Lyrics) {
        var pieces: [[LyricWord]] = []
        for line in lyrics.lines where !line.isGap {
            let texts = line.words.map(\.text)
            for range in PosterTiming.phrases(texts.count, most: BillboardConfig.blockWords, texts: texts) {
                pieces.append(Array(line.words[range]))
            }
        }
        for (number, words) in pieces.enumerated() {
            let next = number + 1 < pieces.count ? pieces[number + 1].first?.start ?? .infinity : .infinity
            let last = words.last?.end ?? 0
            blocks.append(Self.block(words, end: min(next, max(last, words.last?.start ?? 0) + BillboardConfig.linger)))
        }
        starts = blocks.map(\.start)
    }

    private static func block(_ words: [LyricWord], end: TimeInterval) -> Block {
        let texts = words.map(\.text)
        let phrases = PosterTiming.phrases(texts.count, most: BillboardConfig.phraseWords, texts: texts)
        var phrase = [Int](repeating: 0, count: words.count)
        for (number, range) in phrases.enumerated() { for index in range { phrase[index] = number } }
        let unit = texts.map { PosterFont.black.width($0, size: 1) }
        let space = PosterFont.black.width(" ", size: 1)
        // The biggest size at which every phrase wraps to fit.
        var type = BillboardConfig.largest
        var rows: [Int] = []
        while true {
            rows = []
            var row = -1
            for range in phrases {
                row += 1
                var used: CGFloat = 0
                for index in range {
                    let width = unit[index] * type
                    if used > 0, used + space * type + width > BillboardConfig.fitWidth {
                        row += 1
                        used = 0
                    }
                    used += (used > 0 ? space * type : 0) + width
                    rows.append(row)
                }
            }
            let tallest = CGFloat(row + 1) * type * BillboardConfig.leading
            let widest = unit.max().map { $0 * type } ?? 0
            if (tallest <= PosterConfig.aspect * BillboardConfig.fitHeight && widest <= BillboardConfig.fitWidth) || type < 0.03 { break }
            type *= 0.95
        }
        return Block(words: words, phrase: phrase, phraseStarts: phrases.map { words[$0.lowerBound].start },
                     start: words.first?.start ?? 0, end: end, type: type, row: rows, widths: unit.map { $0 * type }, space: space * type)
    }

    func block(at time: TimeInterval) -> Int {
        PosterTiming.current(starts, at: time)
    }
}

/// The "Billboard" poster: huge slanted words on black, a phrase at a time, each popping in as
/// it's sung — the newest pink, the rest of its phrase white, earlier phrases blue. The block
/// re-centres as it grows and is set as big as the whole of it will go.
struct BillboardView: View {
    var script: BillboardScript
    var time: TimeInterval
    var width: CGFloat
    /// The screen's height when it fills the screen; nil for a card.
    var height: CGFloat? = nil

    private struct Placed: Identifiable {
        var id: Int
        var text: String
        var x: CGFloat
        var baseline: CGFloat
        var color: Color
        var pop: Double
        var leave: Double
    }

    var body: some View {
        PosterCard(width: width, height: height) { size in
            glow(in: size)
        } content: { size in
            let current = script.block(at: time)
            ZStack(alignment: .topLeading) {
                if current > 0 { block(current - 1, in: size) }
                if current >= 0 { block(current, in: size) }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }

    private func glow(in size: CGSize) -> some View {
        let breathe = { (speed: Double, phase: Double) in CGFloat(1 + 0.07 * sin(time * speed + phase)) }
        return ZStack {
            Color(hex: 0x050308)
            RadialGradient(colors: [Color(hex: 0xC0367F, opacity: 0.6), .clear], center: UnitPoint(x: 0, y: 0),
                           startRadius: 0, endRadius: size.width * 0.5 * breathe(0.6, 0))
            RadialGradient(colors: [Color(hex: 0xC8408A, opacity: 0.42), .clear], center: UnitPoint(x: 0.5, y: 1.08),
                           startRadius: 0, endRadius: size.width * 0.48 * breathe(0.45, 1.7))
            RadialGradient(colors: [Color(hex: 0xB4B0FF, opacity: 0.6), .clear], center: UnitPoint(x: 0, y: 1.02),
                           startRadius: 0, endRadius: size.width * 0.34 * breathe(0.7, 3.1))
            RadialGradient(colors: [Color(hex: 0x8C86F0, opacity: 0.3), .clear], center: UnitPoint(x: 1, y: 1),
                           startRadius: 0, endRadius: size.width * 0.3 * breathe(0.5, 4.4))
        }
    }

    @ViewBuilder
    private func block(_ index: Int, in size: CGSize) -> some View {
        let block = script.blocks[index]
        let type = block.type * size.width
        let top = PosterFont.black.ascent * type
        ForEach(placed(block, in: size)) { word in
            let pop = word.pop
            let shear = BillboardConfig.slant * CGFloat(min(1, pop * 1.4))
            Text(word.text)
                .font(PosterFont.black.font(size: type))
                .foregroundStyle(word.color)
                .fixedSize()
                .transformEffect(CGAffineTransform(a: 1, b: 0, c: -shear, d: 1, tx: shear * top, ty: 0))
                .scaleEffect(x: 0.86 + 0.14 * CGFloat(Motion.backOut(pop * BillboardConfig.pop, duration: BillboardConfig.pop, overshoot: 1.3)),
                             y: 1.32 - 0.32 * CGFloat(Motion.backOut(pop * BillboardConfig.pop, duration: BillboardConfig.pop, overshoot: 1.3)),
                             anchor: UnitPoint(x: 0.5, y: 0.8))
                .opacity(min(1, pop * 5) * (1 - word.leave))
                .blur(radius: type * 0.08 * word.leave)
                .offset(x: word.x, y: word.baseline - top + type * 0.14 * word.leave)
        }
    }

    /// Where each sung word of `block` sits now: rows centered on the words so far, the block
    /// centered down the card, easing over as each new word arrives.
    private func placed(_ block: BillboardScript.Block, in size: CGSize) -> [Placed] {
        let shown = block.words.filter { $0.start <= time }.count
        guard shown > 0 else { return [] }
        let settle = PosterTiming.easeOut(time - block.words[shown - 1].start, BillboardConfig.settle)
        let now = layout(block, count: shown, in: size)
        let before = shown > 1 ? layout(block, count: shown - 1, in: size) : now
        var words: [Placed] = []
        for index in 0..<shown {
            let to = now[index]
            var from = index < shown - 1 ? before[index] : to
            if index == shown - 1, index > 0 {
                // The new word rides along with its row as the row re-centres, and with the block
                // as it moves up for a new row, so it never lands on its neighbor.
                let neighbor = block.row[index - 1] == block.row[index] ? index - 1 : 0
                let lead = (x: now[neighbor].x - before[neighbor].x, y: now[neighbor].y - before[neighbor].y)
                from = CGPoint(x: to.x - (block.row[index - 1] == block.row[index] ? lead.x : 0), y: to.y - lead.y)
            }
            let word = block.words[index]
            let pop = Motion.clamp((time - word.start) / BillboardConfig.pop)
            let leave = Motion.clamp((time - block.end - Double(index) * BillboardConfig.leaveStagger) / BillboardConfig.leave)
            words.append(Placed(id: index, text: word.text, x: from.x + (to.x - from.x) * CGFloat(settle),
                                baseline: from.y + (to.y - from.y) * CGFloat(settle), color: color(block, index, newest: shown - 1), pop: pop, leave: leave))
        }
        return words
    }

    /// The left edge and baseline of each of the first `count` words.
    private func layout(_ block: BillboardScript.Block, count: Int, in size: CGSize) -> [CGPoint] {
        let type = block.type * size.width
        let rows = (block.row.prefix(count).max() ?? 0) + 1
        let lineHeight = type * BillboardConfig.leading
        // Centered on the cap height, so a single row sits in the middle.
        let firstBaseline = size.height / 2 - CGFloat(rows) * lineHeight / 2 + lineHeight * 0.5 + type * 0.36
        var points = [CGPoint](repeating: .zero, count: count)
        for row in 0..<rows {
            let members = (0..<count).filter { block.row[$0] == row }
            let total = members.reduce(CGFloat(0)) { $0 + block.widths[$1] * size.width }
                + CGFloat(max(0, members.count - 1)) * block.space * size.width
            var x = size.width / 2 - total / 2
            for index in members {
                points[index] = CGPoint(x: x, y: firstBaseline + CGFloat(row) * lineHeight)
                x += block.widths[index] * size.width + block.space * size.width
            }
        }
        return points
    }

    private func color(_ block: BillboardScript.Block, _ index: Int, newest: Int) -> Color {
        var rgb = BillboardConfig.newest
        if index < block.words.count - 1 {
            let stepped = block.words[index + 1].start
            rgb = rgb.mixed(with: BillboardConfig.sung, (time - stepped) / 0.15)
        }
        let phrase = block.phrase[index]
        if phrase + 1 < block.phraseStarts.count {
            let moved = block.phraseStarts[phrase + 1]
            rgb = rgb.mixed(with: BillboardConfig.earlier, (time - moved) / 0.2)
        }
        return rgb.color
    }
}
