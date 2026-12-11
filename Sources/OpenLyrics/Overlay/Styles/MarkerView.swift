import SwiftUI

/// Marker tuning. Lengths are fractions of the card width unless they say otherwise.
enum MarkerConfig {
    /// Rows of prose down the card. Sane range: 6–11.
    static let rowsPerCard: CGFloat = 8.3
    /// Row height over type size.
    static let leading: CGFloat = 1.38
    /// Most words a highlighted phrase takes; longer lines split.
    static let phraseWords = 5
    /// Where the phrase starts across the card when its page comes up.
    static let phraseStart: CGFloat = 0.36
    /// The page pans once the highlighter passes this far across.
    static let panFrom: CGFloat = 0.62
    /// The target row's baseline, down the card (fraction of the height).
    static let baseline: CGFloat = 0.5
    /// Rows drawn above and below the phrase's row.
    static let rowsAround = 12
    /// The whip to the next phrase: out, then in, around its first word.
    static let whipOut: TimeInterval = 0.3
    static let whipIn: TimeInterval = 0.3
    /// The new page lands this long before the phrase's first word.
    static let landBefore: TimeInterval = 0.12
    /// Range of spots a phrase lands at across the card, and of its row down it.
    static let phraseStarts: ClosedRange<CGFloat> = 0.16...0.42
    static let baselines: ClosedRange<CGFloat> = 0.36...0.62
    /// Share of moves that are a zoom punch rather than a whip.
    static let zoomShare = 0.25

    static let page = PosterRGB(0xD6E5FB)
    static let prose = Color(hex: 0x1E3458)
    static let phrase = Color(hex: 0x121F3D)
    static let marker = Color(hex: 0xD6BC00)
    static let lit = Color(hex: 0xE6FF3E)
}

/// The song cut into phrases, each set into its own patch of an invented page of prose.
struct MarkerScript: Sendable {
    struct Chunk: Sendable {
        /// The words, as indexes into `entries`.
        var words: Range<Int>
        var start: TimeInterval
        /// Prose on the phrase's row before and after it.
        var before: String
        var after: String
        /// The rows above and below, nearest first.
        var above: [String]
        var below: [String]
        var italic: Bool
        /// How the view gets here from the last phrase: the direction of the whip (degrees, 0 is
        /// to the right) or, now and then, a zoom punch instead.
        var whip: Double
        var zoom: Bool
        /// Where the phrase lands across and down the card.
        var across: CGFloat
        var down: CGFloat
    }

    var entries: [LensLayout.Entry] = []
    var chunks: [Chunk] = []

    static let empty = MarkerScript()

    private init() {}

    init(entries: [LensLayout.Entry]) {
        self.entries = entries
        var lineStart = 0
        var number = 0
        var direction = 1
        while lineStart < entries.count {
            var lineEnd = lineStart
            while lineEnd < entries.count, entries[lineEnd].line == entries[lineStart].line { lineEnd += 1 }
            let texts = entries[lineStart..<lineEnd].map(\.word.text)
            for range in PosterTiming.phrases(texts.count, most: MarkerConfig.phraseWords, texts: texts) {
                let words = (lineStart + range.lowerBound)..<(lineStart + range.upperBound)
                var chunk = Self.chunk(number, words: words, start: entries[words.lowerBound].word.start)
                // Each whip turns at least a quarter round from the last, so no two run the same way.
                direction = (direction + 2 + Int(PosterTiming.random(number, 0xD1E) * 5)) % 8
                chunk.whip = Double(direction) * 45 + 20 * (PosterTiming.random(number, 0xA9) - 0.5)
                chunk.zoom = number > 0 && PosterTiming.random(number, 0x2007) < MarkerConfig.zoomShare
                chunk.across = MarkerConfig.phraseStarts.lowerBound
                    + (MarkerConfig.phraseStarts.upperBound - MarkerConfig.phraseStarts.lowerBound) * CGFloat(PosterTiming.random(number, 0xAC20))
                chunk.down = MarkerConfig.baselines.lowerBound
                    + (MarkerConfig.baselines.upperBound - MarkerConfig.baselines.lowerBound) * CGFloat(PosterTiming.random(number, 0xD0E1))
                if number == 0 {
                    chunk.across = MarkerConfig.phraseStart
                    chunk.down = MarkerConfig.baseline
                }
                chunks.append(chunk)
                number += 1
            }
            lineStart = lineEnd
        }
    }

    private static func chunk(_ number: Int, words: Range<Int>, start: TimeInterval) -> Chunk {
        let italic = number > 0 && PosterTiming.random(number, 0x17A1) < 0.34
        let font: PosterFont = italic ? .serifItalic : .serif
        var stream = MarkerProse.stream(from: Int(PosterTiming.random(number, 0x9A6E) * 1000))
        // The phrase follows the end of a sentence, the row reaching back past the left edge
        // far enough that a whip never shows where it begins.
        let typeShare = PosterConfig.aspect / MarkerConfig.rowsPerCard / MarkerConfig.leading
        let need = (MarkerConfig.phraseStarts.upperBound + 1.1) / typeShare
        var before: [String] = []
        while font.width(before.joined(separator: " ") + " ", size: 1) < need { before.insert(contentsOf: stream.sentence(), at: 0) }
        while before.count > 1, font.width(before.dropFirst().joined(separator: " ") + " ", size: 1) >= need { before.removeFirst() }
        let after = stream.row(characters: 90)
        let above = (0..<MarkerConfig.rowsAround).map { _ in stream.row(characters: 170) }
        let below = (0..<MarkerConfig.rowsAround).map { _ in stream.row(characters: 170) }
        return Chunk(words: words, start: start, before: before.joined(separator: " ") + " ", after: " " + after,
                     above: above, below: below, italic: italic, whip: -30, zoom: false,
                     across: MarkerConfig.phraseStart, down: MarkerConfig.baseline)
    }

    /// The phrase on the page at `time` (or the first), and the next one.
    func chunk(at time: TimeInterval) -> Int {
        var low = 0, high = chunks.count - 1, found = 0
        while low <= high {
            let middle = (low + high) / 2
            if chunks[middle].start - MarkerConfig.landBefore <= time { found = middle; low = middle + 1 } else { high = middle - 1 }
        }
        return found
    }
}

/// The page's filler: plain invented sentences, nothing from any book or song.
enum MarkerProse {
    static let sentences = [
        "The rain had stopped by the time the lamps came on along the harbour road.",
        "Nobody in the house could say when the clock on the landing had last been wound.",
        "She kept the letters in a tin box under the stairs, tied up with green string.",
        "By the end of the week the river had risen almost to the second step.",
        "The baker on the corner opened late on Sundays and closed whenever he liked.",
        "There was a smell of cut grass and engine oil drifting over the fence.",
        "In the morning the fields were white with frost and the pond had frozen at the edges.",
        "He walked the long way round so he could pass the old cinema on Quay Street.",
        "The train was twenty minutes late and the platform had filled with umbrellas.",
        "Every summer the family rented the same narrow house with the blue shutters.",
        "A gull stood on the chimney pot and watched the boats come in.",
        "The last of the light lay across the table like a folded cloth.",
        "Somewhere down the hall a radio was playing with the volume turned low.",
        "They argued for an hour about the map and then took the wrong road anyway.",
        "The garden gate had a latch that only opened if you lifted it first.",
        "Her brother painted the kitchen yellow one weekend and nobody ever changed it.",
        "At the top of the hill the wind came from every direction at once.",
        "The shop sold buttons, thread, postcards and very old sweets in tall jars.",
        "When the power went out they lit candles and played cards until midnight.",
        "The bridge had been painted so many times that the rivets were soft and round.",
        "On the third evening the visitors finally arrived with a car full of luggage.",
        "Snow had settled on the window ledges and muffled the sound of the street.",
        "The ferry left at seven and came back, if the weather allowed, at half past four.",
        "He kept a notebook of the birds he saw and the dates he first heard them.",
        "The kettle took so long to boil that they often forgot it was on.",
        "Under the floorboards they found a penny, a marble and a key to nothing.",
        "By noon the market was crowded and the fruit sellers were calling out prices.",
        "The orchard ran down to the stream, and the stream ran down to the sea.",
        "Most of the houses on the lane had their names painted on slate by the door.",
        "It was the kind of afternoon that seemed to go on for several days.",
    ]

    /// Sentences one after another, starting at `seed`.
    struct Stream {
        var cursor: Int
        var words: [Substring] = []

        mutating func next() -> String {
            if words.isEmpty {
                words = MarkerProse.sentences[cursor % MarkerProse.sentences.count].split(separator: " ")
                cursor += 7
            }
            return String(words.removeFirst())
        }

        /// The next whole sentence.
        mutating func sentence() -> [String] {
            words.removeAll()
            defer { cursor += 7 }
            return MarkerProse.sentences[cursor % MarkerProse.sentences.count].split(separator: " ").map(String.init)
        }

        /// About `characters` worth of words.
        mutating func row(characters: Int) -> String {
            var row = ""
            while row.count < characters { row += (row.isEmpty ? "" : " ") + next() }
            return row
        }
    }

    static func stream(from seed: Int) -> Stream { Stream(cursor: seed % sentences.count) }
}

/// The "Marker" poster: a page of prose, zoomed right in, with the line set into it in bold. A
/// highlighter sweeps along it letter by letter as it's sung while the page pans to keep up, then
/// the view whips off to the next phrase somewhere else on the page.
struct MarkerView: View {
    var script: MarkerScript
    var time: TimeInterval
    var width: CGFloat
    /// The screen's height when it fills the screen; nil for a card.
    var height: CGFloat? = nil

    var body: some View {
        PosterCard(width: width, height: height) { _ in
            MarkerConfig.page.color
        } content: { size in
            if !script.chunks.isEmpty {
                let index = script.chunk(at: time)
                let row = size.height / MarkerConfig.rowsPerCard
                // A move runs across each change of page, half before it and half after, with both
                // pages on screen side by side, like one camera sweeping over a big sheet.
                let switchAt = { (chunk: Int) in script.chunks[chunk].start - MarkerConfig.landBefore }
                let outgoing: Int? = index + 1 < script.chunks.count && time >= switchAt(index + 1) - MarkerConfig.whipOut ? index
                    : index > 0 && time < switchAt(index) + MarkerConfig.whipIn ? index - 1 : nil
                if let from = outgoing {
                    let to = from + 1
                    let progress = Motion.clamp((time - (switchAt(to) - MarkerConfig.whipOut)) / (MarkerConfig.whipOut + MarkerConfig.whipIn))
                    move(from: script.chunks[from], to: script.chunks[to], progress: progress, size: size, row: row)
                } else {
                    page(script.chunks[index], size: size, row: row)
                }
            }
        }
    }

    /// The sweep from one page to the next: eased in and out, smeared along the way in proportion
    /// to its speed. A zoom pushes into the old page while the new one comes up out of it.
    @ViewBuilder
    private func move(from: MarkerScript.Chunk, to: MarkerScript.Chunk, progress: Double, size: CGSize, row: CGFloat) -> some View {
        let eased = CGFloat(progress * progress * (3 - 2 * progress))
        // Speed through the move: 0 at either end, 1 in the middle.
        let speed = CGFloat(4 * progress * (1 - progress))
        if to.zoom {
            ZStack {
                page(from, size: size, row: row)
                    .scaleEffect(1 + 1.6 * eased)
                    .opacity(Double(1 - eased))
                page(to, size: size, row: row)
                    .scaleEffect(0.55 + 0.45 * eased)
                    .opacity(Double(min(1, eased * 1.6)))
            }
            .blur(radius: row * 0.12 * speed)
        } else {
            let angle = Angle.degrees(to.whip)
            let direction = CGPoint(x: cos(angle.radians), y: sin(angle.radians))
            // A card's width sideways or a card's height up or down, so the pages sit edge to edge.
            let reach = 1.0 / (pow(direction.x, 2) + pow(direction.y / (size.height / size.width), 2)).squareRoot()
            let span = size.width * reach
            ZStack(alignment: .topLeading) {
                // Each page clipped to the card, or the long rows of one run over the other.
                page(from, size: size, row: row).clipped()
                    .offset(x: -direction.x * span * eased, y: -direction.y * span * eased)
                page(to, size: size, row: row).clipped()
                    .offset(x: direction.x * span * (1 - eased), y: direction.y * span * (1 - eased))
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .streakBlur(size.width * 0.045 * speed, angle: angle, across: row * 0.06 * speed + 0.5, copies: 5)
        }
    }

    private func page(_ chunk: MarkerScript.Chunk, size: CGSize, row: CGFloat) -> some View {
        let type = row / MarkerConfig.leading
        let serif: PosterFont = chunk.italic ? .serifItalic : .serif
        let words = Array(script.entries[chunk.words])
        let space = PosterFont.heavy.width(" ", size: type)
        let widths = words.map { PosterFont.heavy.width($0.word.text, size: type) }
        var lefts: [CGFloat] = []
        var x: CGFloat = 0
        for width in widths {
            lefts.append(x)
            x += width + space
        }
        let phraseWidth = max(0, x - space)
        // How far the highlighter has got along the phrase.
        var head: CGFloat = 0
        for (index, entry) in words.enumerated() where time >= entry.word.start {
            head = lefts[index] + widths[index] * CGFloat(entry.word.progress(at: time))
        }
        let sung = words.first.map { time >= $0.word.start } ?? false
        // The page drifts a little, and pans once the highlighter nears the right.
        let age = max(0, time - chunk.start)
        let reach = size.width * chunk.across + head - size.width * MarkerConfig.panFrom
        let soft = size.width * 0.05
        let pan = soft * CGFloat(log(1 + exp(Double(reach / soft)))) + size.width * 0.01 * CGFloat(age)
        let phraseX = size.width * chunk.across - pan
        let baseline = size.height * chunk.down - row * 0.12 * CGFloat(min(age, 6))
        let beforeWidth = serif.width(chunk.before, size: type)
        let left = phraseX - beforeWidth
        let serifTop = serif.ascent * type
        let sansTop = PosterFont.heavy.ascent * type

        return ZStack(alignment: .topLeading) {
            // The prose only moves as one, so it's laid out once per page and slid about whole.
            MarkerPageProse(above: chunk.above, below: chunk.below, before: chunk.before, after: chunk.after,
                        afterX: beforeWidth + phraseWidth, italic: chunk.italic, type: type, row: row)
                .equatable()
                .offset(x: left, y: baseline - serifTop)
            if sung {
                RoundedRectangle(cornerRadius: type * 0.3, style: .continuous)
                    .fill(MarkerConfig.marker)
                    .frame(width: head + type * 0.24, height: type * 1.12)
                    .offset(x: phraseX - type * 0.14, y: baseline - type * 0.86)
            }
            phrase(words, lefts: lefts, size: type, color: MarkerConfig.phrase)
                .offset(x: phraseX, y: baseline - sansTop)
            if sung {
                phrase(words, lefts: lefts, size: type, color: MarkerConfig.lit)
                    .mask(alignment: .topLeading) {
                        Rectangle().frame(width: head + type * 0.02, height: type * 2)
                    }
                    .offset(x: phraseX, y: baseline - sansTop)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }


    private func phrase(_ words: [LensLayout.Entry], lefts: [CGFloat], size: CGFloat, color: Color) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, entry in
                Text(entry.word.text).font(PosterFont.heavy.font(size: size)).foregroundStyle(color).fixedSize()
                    .offset(x: lefts[index])
            }
        }
        .frame(width: (lefts.last ?? 0) + size * 8, height: size * 1.6, alignment: .topLeading)
    }
}

/// The page's prose around the phrase, placed from the start of its row: the rows above and below,
/// the words before and after. It only changes with the page, so it isn't redrawn as the page pans.
private struct MarkerPageProse: View, Equatable {
    var above: [String]
    var below: [String]
    var before: String
    var after: String
    var afterX: CGFloat
    var italic: Bool
    var type: CGFloat
    var row: CGFloat

    var body: some View {
        // One canvas, no layout: the rows are drawn straight in, top row first.
        let font: PosterFont = italic ? .serifItalic : .serif
        let rows = above.reversed() + [before] + below
        let width = max(rows.map { font.width($0, size: type) }.max() ?? 0, afterX + font.width(after, size: type)) + type
        let height = row * CGFloat(rows.count) + type
        let top = row * CGFloat(above.count)
        Canvas(rendersAsynchronously: false) { context, _ in
            for (number, text) in rows.enumerated() {
                context.draw(line(text, font), at: CGPoint(x: 0, y: row * CGFloat(number)), anchor: .topLeading)
            }
            context.draw(line(after, font), at: CGPoint(x: afterX, y: top), anchor: .topLeading)
        }
        .frame(width: width, height: height)
        .offset(y: -top)
        .frame(width: 0, height: 0, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func line(_ text: String, _ font: PosterFont) -> Text {
        Text(text).font(font.font(size: type)).foregroundColor(MarkerConfig.prose)
    }
}
