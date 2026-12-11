import SwiftUI

/// Ticker tuning. Sizes are fractions of the card width.
enum TickerConfig {
    /// Words in the box: the sung pair. Sane range: 1–3.
    static let groupWords = 2
    static let boxType: CGFloat = 0.062
    static let neighborType: CGFloat = 0.027
    static let blurType: CGFloat = 0.029
    /// Neighbor words shown each side of the box.
    static let neighbors = 2
    /// How often the blurred text around the row jumps somewhere else in the song.
    static let jumpEvery: TimeInterval = 0.13
    /// Seconds the box takes to widen for a new word, and a new pair to come in.
    static let grow: TimeInterval = 0.14
    static let swap: TimeInterval = 0.12
    /// Down the card (fractions of its height).
    static let aboveCenter: CGFloat = 0.3
    static let rowBaseline: CGFloat = 0.5
    static let belowFirst: CGFloat = 0.6
    static let blurLeft: CGFloat = 0.19
    static let blurWidth: CGFloat = 0.62

    static let box = Color(hex: 0xE5EE3E)
    static let boxText = Color(hex: 0x1E2AE0)
    static let neighbor = Color(hex: 0x1A1B52)
    static let blurText = Color(hex: 0x2B2F86)
}

/// The song in pairs of words, for the box.
struct TickerScript: Sendable {
    struct Group: Sendable {
        var words: Range<Int>
        var start: TimeInterval
    }

    var entries: [LensLayout.Entry] = []
    var groups: [Group] = []
    var starts: [TimeInterval] = []

    static let empty = TickerScript()

    private init() {}

    init(entries: [LensLayout.Entry]) {
        self.entries = entries
        var index = 0
        while index < entries.count {
            var end = index + 1
            // Pairs, but a comma or the end of a line closes a group early.
            while end < entries.count, end - index < TickerConfig.groupWords, entries[end].line == entries[index].line,
                  !entries[end - 1].word.text.hasSuffix(",") {
                end += 1
            }
            groups.append(Group(words: index..<end, start: entries[index].word.start))
            index = end
        }
        starts = groups.map(\.start)
    }

    func group(at time: TimeInterval) -> Int {
        max(0, PosterTiming.current(starts, at: time))
    }
}

/// The "Ticker" poster: the words being sung in a yellow box in the middle of a pale page, the
/// words just before and after small on either side. Above and below, the rest of the song
/// races past, blurred and jumping about, as if the page were scrolling too fast to read.
struct TickerView: View {
    var script: TickerScript
    var time: TimeInterval
    var width: CGFloat

    var body: some View {
        PosterCard(width: width) { size in
            RadialGradient(colors: [Color(hex: 0xE4E7FF), Color(hex: 0xBAC2F3)], center: UnitPoint(x: 0.52, y: 0.42),
                           startRadius: size.width * 0.08, endRadius: size.width * 0.66)
        } content: { size in
            if !script.groups.isEmpty {
                ZStack(alignment: .topLeading) {
                    racing(in: size)
                    let index = script.group(at: time)
                    let swap = index == 0 ? 1 : Motion.clamp((time - script.groups[index].start) / TickerConfig.swap)
                    if swap < 1 {
                        row(index - 1, in: size, finished: true).opacity((1 - swap) * (1 - swap))
                    }
                    row(index, in: size, finished: false)
                        .opacity(swap)
                        .scaleEffect(0.94 + 0.06 * Motion.backOut(time - script.groups[index].start, duration: 0.22, overshoot: 1.4),
                                     anchor: UnitPoint(x: 0.5, y: TickerConfig.rowBaseline))
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
        }
    }

    /// The pair in its box with its neighbors. `finished` draws it with every word sung.
    private func row(_ index: Int, in size: CGSize, finished: Bool) -> some View {
        let group = script.groups[index]
        let entries = script.entries
        let boxType = size.width * TickerConfig.boxType
        let smallType = size.width * TickerConfig.neighborType
        let pad = boxType * 0.13
        let gap = smallType * 0.9
        let words = Array(entries[group.words])
        let space = PosterFont.black.width(" ", size: boxType)
        let widths = words.map { PosterFont.black.width($0.word.text, size: boxType) }
        var lefts: [CGFloat] = []
        var x: CGFloat = 0
        for width in widths {
            lefts.append(x)
            x += width + space
        }
        let full = x - space
        // How much of the pair is sung, eased as the box widens for each word.
        let sung = finished ? words.count : max(1, words.filter { $0.word.start <= time }.count)
        func span(_ count: Int) -> CGFloat { count == 0 ? 0 : lefts[count - 1] + widths[count - 1] }
        let grow = finished || sung < 2 ? 1 : PosterTiming.easeOut(time - words[sung - 1].word.start, TickerConfig.grow)
        let shown = span(sung - 1) + (span(sung) - span(sung - 1)) * CGFloat(grow)
        let before = (max(0, group.words.lowerBound - TickerConfig.neighbors)..<group.words.lowerBound).map { entries[$0].word.text }.joined(separator: " ")
        let after = (group.words.upperBound..<min(entries.count, group.words.upperBound + TickerConfig.neighbors)).map { entries[$0].word.text }.joined(separator: " ")
        let beforeWidth = before.isEmpty ? 0 : PosterFont.black.width(before, size: smallType)
        let afterWidth = after.isEmpty ? 0 : PosterFont.black.width(after, size: smallType)
        // Laid out for the whole pair, so the box's left edge stays put as it widens.
        let total = beforeWidth + gap + full + pad * 2 + gap + afterWidth
        let boxLeft = size.width / 2 - total / 2 + beforeWidth + gap
        let baseline = size.height * TickerConfig.rowBaseline
        let bigTop = PosterFont.black.ascent * boxType
        let smallTop = PosterFont.black.ascent * smallType

        return ZStack(alignment: .topLeading) {
            Text(before).font(PosterFont.black.font(size: smallType)).foregroundStyle(TickerConfig.neighbor).fixedSize()
                .offset(x: boxLeft - gap - beforeWidth, y: baseline - smallTop)
            Rectangle().fill(TickerConfig.box)
                .frame(width: shown + pad * 2, height: boxType * 1.06)
                .offset(x: boxLeft, y: baseline - boxType * 0.84)
            ForEach(0..<sung, id: \.self) { number in
                let fade = finished || number < sung - 1 ? 1 : Motion.clamp((time - words[number].word.start) / 0.08)
                Text(words[number].word.text).font(PosterFont.black.font(size: boxType)).foregroundStyle(TickerConfig.boxText).fixedSize()
                    .opacity(fade)
                    .offset(x: boxLeft + pad + lefts[number], y: baseline - bigTop)
            }
            Text(after).font(PosterFont.black.font(size: smallType)).foregroundStyle(TickerConfig.neighbor).fixedSize()
                .offset(x: boxLeft + shown + pad * 2 + gap, y: baseline - smallTop)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// The song racing past above and below the row: a fresh stretch every jump, the last one
    /// ghosting out behind it.
    private func racing(in size: CGSize) -> some View {
        let jump = Int((time / TickerConfig.jumpEvery).rounded(.down))
        let since = time - Double(jump) * TickerConfig.jumpEvery
        return ZStack(alignment: .topLeading) {
            if since < 0.05 {
                stretch(jump - 1, in: size)
                    .opacity(0.4 * (1 - since / 0.05))
                    .offset(x: size.width * 0.025 * CGFloat(1 - since / 0.05))
            }
            stretch(jump, in: size)
                .opacity(min(1, 0.55 + since / 0.05))
                .offset(x: -size.width * 0.012 * CGFloat(max(0, 1 - since / 0.05)))
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func stretch(_ jump: Int, in size: CGSize) -> some View {
        let type = size.width * TickerConfig.blurType
        let words = script.entries.map(\.word.text)
        let above = lines(from: Int(PosterTiming.random(jump, 0xAB0E) * Double(words.count)), words: words,
                          count: PosterTiming.random(jump, 0x2111) < 0.3 ? 2 : 1, width: size.width * 0.56, type: type)
        let below = lines(from: Int(PosterTiming.random(jump, 0xBE10) * Double(words.count)), words: words,
                          count: 3, width: size.width * TickerConfig.blurWidth, type: type)
        let top = PosterFont.black.ascent * type
        let lineGap = type * 1.18
        return ZStack(alignment: .topLeading) {
            ForEach(Array(above.enumerated()), id: \.offset) { number, line in
                blurLine(line, type: type)
                    .streakBlur(size.width * 0.045, angle: .zero, across: type * 0.14)
                    .opacity(0.85)
                    .offset(x: size.width * 0.22, y: size.height * TickerConfig.aboveCenter + lineGap * (CGFloat(number) - CGFloat(above.count) / 2) - top * 0.5)
            }
            ForEach(Array(below.enumerated()), id: \.offset) { number, line in
                let blur = type * [0.0, 0.035, 0.065][min(number, 2)]
                ZStack(alignment: .topLeading) {
                    if number > 0 {
                        // A little color fringing as the blur gets heavier.
                        blurLine(line, type: type, color: Color(hex: 0xE0306A)).opacity(0.3).offset(x: -type * 0.06 * CGFloat(number))
                        blurLine(line, type: type, color: Color(hex: 0x3A6BFF)).opacity(0.3).offset(x: type * 0.06 * CGFloat(number))
                    }
                    blurLine(line, type: type)
                }
                .blur(radius: blur)
                .streakBlur(type * [0, 0.18, 0.4][min(number, 2)], angle: .zero, across: max(blur, 0.5))
                .offset(x: size.width * TickerConfig.blurLeft, y: size.height * TickerConfig.belowFirst + lineGap * CGFloat(number) - top)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func blurLine(_ text: String, type: CGFloat, color: Color = TickerConfig.blurText) -> some View {
        Text(text).font(PosterFont.black.font(size: type)).foregroundStyle(color).fixedSize()
    }

    /// `count` lines of the song's words from `start`, wrapping round the end, each at most `width`.
    private func lines(from start: Int, words: [String], count: Int, width: CGFloat, type: CGFloat) -> [String] {
        guard !words.isEmpty else { return [] }
        var lines: [String] = []
        var index = start
        let space = PosterFont.black.width(" ", size: type)
        for _ in 0..<count {
            var line: [String] = []
            var used: CGFloat = 0
            while line.count < 40 {
                let word = words[index % words.count]
                let extra = PosterFont.black.width(word, size: type) + (line.isEmpty ? 0 : space)
                if !line.isEmpty, used + extra > width { break }
                line.append(word)
                used += extra
                index += 1
            }
            lines.append(line.joined(separator: " "))
        }
        return lines
    }
}
