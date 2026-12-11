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
    static let rowBaseline: CGFloat = 0.5
    /// Line spacing of the racing text, over its size.
    static let lineSpacing: CGFloat = 1.22
    /// The racing text in bands by distance from the row (in lines): each further band blurrier,
    /// smeared sideways and fainter, so the eye stays on the box.
    struct Band {
        var distances: ClosedRange<Int>
        var blur: CGFloat
        var streak: CGFloat
        var opacity: Double
        var fringe: Bool
    }
    static let bands = [
        Band(distances: 1...1, blur: 0, streak: 0, opacity: 0.95, fringe: false),
        Band(distances: 2...2, blur: 0.03, streak: 0.2, opacity: 0.85, fringe: true),
        Band(distances: 3...99, blur: 0.065, streak: 0.5, opacity: 0.66, fringe: false),
    ]
    /// Words beyond the near neighbors that run the row out to the card's edges.
    static let outerWords = 14
    /// Different racing pages drawn per song and size, dealt out a jump at a time.
    static let pages = 8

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
    /// The screen's height when it fills the screen; nil for a card.
    var height: CGFloat? = nil
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        PosterCard(width: width, height: height) { size in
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
        // Beyond them, the row runs on to both edges, blurred.
        let outerBefore = (max(0, group.words.lowerBound - TickerConfig.neighbors - TickerConfig.outerWords)..<max(0, group.words.lowerBound - TickerConfig.neighbors))
            .map { entries[$0].word.text }.joined(separator: " ")
        let outerAfter = (min(entries.count, group.words.upperBound + TickerConfig.neighbors)..<min(entries.count, group.words.upperBound + TickerConfig.neighbors + TickerConfig.outerWords))
            .map { entries[$0].word.text }.joined(separator: " ")
        let outerBeforeWidth = outerBefore.isEmpty ? 0 : PosterFont.black.width(outerBefore, size: smallType)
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
            Group {
                Text(outerBefore).font(PosterFont.black.font(size: smallType)).foregroundStyle(TickerConfig.neighbor).fixedSize()
                    .offset(x: boxLeft - gap - beforeWidth - (before.isEmpty ? 0 : gap * 1.1) - outerBeforeWidth, y: baseline - smallTop)
                Text(outerAfter).font(PosterFont.black.font(size: smallType)).foregroundStyle(TickerConfig.neighbor).fixedSize()
                    .offset(x: boxLeft + shown + pad * 2 + gap + afterWidth + (after.isEmpty ? 0 : gap * 1.1), y: baseline - smallTop)
            }
            .blur(radius: smallType * 0.05)
            .opacity(0.6)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// The song racing past above and below the row: a fresh stretch every jump, the last one
    /// ghosting out behind it.
    private func racing(in size: CGSize) -> some View {
        let jump = Int((time / TickerConfig.jumpEvery).rounded(.down))
        let since = time - Double(jump) * TickerConfig.jumpEvery
        // Each jump lands with a quick sideways judder, smeared as it settles.
        let settle = CGFloat(max(0, 1 - since / 0.05))
        // The page only changes at a jump, so each one is drawn once, blurs and all, and reused
        // from then on: a handful of pages, stepping three or four along each jump so the same
        // one never shows twice running.
        let pick = (jump * 3 + jump / TickerConfig.pages) % TickerConfig.pages
        let pad = size.width * TickerConfig.blurType
        return Group {
            if let image = TickerPages.shared.page(pick, key: pageKey(size), render: {
                stretch(pick, in: size).padding(pad)
            }) {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .frame(width: size.width + pad * 2, height: size.height + pad * 2)
                    .offset(x: -pad, y: -pad)
            }
        }
        .streakBlur(size.width * 0.02 * settle, angle: .zero, across: 0.5, copies: 2)
        .opacity(min(1, 0.6 + since / 0.05))
        .offset(x: -size.width * 0.014 * settle)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func pageKey(_ size: CGSize) -> TickerPages.Key {
        TickerPages.Key(width: Int(size.width.rounded()), height: Int(size.height.rounded()), scale: displayScale,
                        words: script.entries.count, first: script.entries.first?.word.start ?? 0,
                        text: script.entries.prefix(8).map(\.word.text).joined(separator: " "))
    }

    /// The page full of the song: lines from the top edge to the bottom, every one running off
    /// both sides, sharper near the row and blurrier further out.
    private func stretch(_ jump: Int, in size: CGSize) -> some View {
        let type = size.width * TickerConfig.blurType
        let words = script.entries.map(\.word.text)
        let lineGap = type * TickerConfig.lineSpacing
        let top = PosterFont.black.ascent * type
        let rowY = size.height * TickerConfig.rowBaseline
        let boxType = size.width * TickerConfig.boxType
        // Baselines above the row up to the top edge, and below it down to the bottom.
        let aboveCount = Int(((rowY - boxType * 1.25) / lineGap).rounded(.up)) + 1
        let belowStart = rowY + boxType * 0.42 + lineGap
        let belowCount = Int(((size.height - belowStart) / lineGap).rounded(.up)) + 2
        let placed: [(distance: Int, baseline: CGFloat)] =
            (0..<aboveCount).map { ($0 + 1, rowY - boxType * 1.25 - lineGap * CGFloat($0)) }
            + (0..<belowCount).map { ($0 + 1, belowStart + lineGap * CGFloat($0)) }
        let texts = placed.indices.map { number in
            lines(from: Int(PosterTiming.random(jump * 64 + number, 0xBE10) * Double(words.count)), words: words,
                  count: 1, width: size.width * 1.35, type: type).first ?? ""
        }
        let shifts = placed.indices.map { CGFloat(PosterTiming.random(jump * 64 + $0, 0x5E1F)) * size.width * 0.2 }
        return ZStack(alignment: .topLeading) {
            // Grouped by distance from the row, one blur per band.
            ForEach(TickerConfig.bands.indices, id: \.self) { band in
                let reach = TickerConfig.bands[band]
                let members = placed.indices.filter { reach.distances.contains(placed[$0].distance) }
                ZStack(alignment: .topLeading) {
                    ForEach(members, id: \.self) { number in
                        let x = -shifts[number]
                        let y = placed[number].baseline - top
                        if reach.fringe {
                            // A little color fringing as the blur gets heavier.
                            blurLine(texts[number], type: type, color: Color(hex: 0xE0306A)).opacity(0.28).offset(x: x - type * 0.1, y: y)
                            blurLine(texts[number], type: type, color: Color(hex: 0x3A6BFF)).opacity(0.28).offset(x: x + type * 0.1, y: y)
                        }
                        blurLine(texts[number], type: type).offset(x: x, y: y)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .modifier(BandBlur(blur: type * reach.blur, streak: type * reach.streak))
                .opacity(reach.opacity)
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

/// A band of the racing text's blur: none at all for the sharp band, so it costs nothing.
private struct BandBlur: ViewModifier {
    var blur: CGFloat
    var streak: CGFloat

    func body(content: Content) -> some View {
        if blur <= 0, streak <= 0 {
            content
        } else {
            content.streakBlur(max(streak, 1), angle: .zero, across: max(blur, 0.5), copies: 3)
        }
    }
}

/// The racing pages, each drawn once into a bitmap. Drawing a page means laying out and blurring
/// some thirty long lines, far too much to redo every frame; showing a bitmap costs next to nothing.
@MainActor
final class TickerPages {
    static let shared = TickerPages()

    struct Key: Hashable {
        var width: Int
        var height: Int
        var scale: CGFloat
        var words: Int
        var first: TimeInterval
        var text: String
    }

    /// Pages by size and song. A few are kept, so the window's preview and the overlay can both
    /// show the ticker without redrawing each other's pages.
    private var images: [Key: [Int: CGImage]] = [:]
    private var used: [Key] = []

    func page(_ page: Int, key: Key, render: () -> some View) -> CGImage? {
        used.removeAll { $0 == key }
        used.append(key)
        while used.count > 3 { images[used.removeFirst()] = nil }
        if let image = images[key]?[page] { return image }
        let renderer = ImageRenderer(content: render())
        renderer.scale = key.scale
        let image = renderer.cgImage
        images[key, default: [:]][page] = image
        return image
    }
}
