import Foundation

/// A sung word at its place on a page of lyrics. Lengths are in multiples of the base font size.
struct PageWord: Sendable {
    var word: LyricWord
    var line: Int
    var index: Int
    /// The word's center; y counts down from the first row.
    var x: Double
    var y: Double
}

/// Sets lyrics in centered rows, like a printed page, breaking long lines.
enum PageLayout {
    static let wordGap = 0.42

    static func page(_ lyrics: Lyrics, maxWidth: Double, rowHeight: Double, lineGap: Double) -> [PageWord] {
        var page: [PageWord] = []
        var y = 0.0
        for (number, line) in lyrics.lines.enumerated() where !line.isGap {
            let set = rows(of: line, maxWidth: maxWidth)
            for row in set {
                page += row.map { PageWord(word: $0.word, line: number, index: $0.index, x: $0.x, y: y) }
                y += rowHeight
            }
            y += lineGap
        }
        return page
    }

    /// The line's words in centered rows no wider than `maxWidth` (a longer word gets its own).
    static func rows(of line: LyricLine, maxWidth: Double) -> [[(word: LyricWord, index: Int, x: Double)]] {
        var rows: [[(word: LyricWord, index: Int, x: Double)]] = []
        var row: [(word: LyricWord, index: Int, x: Double)] = []
        var width = 0.0
        func finish() {
            guard !row.isEmpty else { return }
            rows.append(row.map { ($0.word, $0.index, $0.x - width / 2) })
            row = []
            width = 0
        }
        for (index, word) in line.words.enumerated() {
            let own = GlyphOutlines.outline(for: word.text).width
            let gap = row.last.map { $0.word.spaceAfter ? wordGap : 0.04 } ?? 0
            if width + gap + own > maxWidth { finish() }
            let before = row.isEmpty ? 0 : gap
            row.append((word, index, width + before + own / 2))
            width += before + own
        }
        finish()
        return rows
    }
}

/// Globe tuning.
enum GlobeConfig {
    static let maxWidth = 8.5
    static let rowHeight = 1.4
    static let lineGap = 0.25
    /// Seconds the globe takes to turn to the next word. Sane range: 0.25–0.6.
    static let turnDuration: TimeInterval = 0.42
    /// How far down and up the page words are drawn.
    static let visible = 6.0
    static let scale = 0.8
    static let warp = Warp.fisheye(halfWidth: 4.6, halfHeight: 2.75, zoom: 1.5)
}

/// The "Globe" style: the whole song printed on a ball that turns to bring the sung word to the
/// front, where it's biggest; the lines around it curve away to the rim.
enum GlobeLayout {
    static func words(on page: [PageWord], starts: [TimeInterval], at time: TimeInterval) -> [PlacedWord] {
        guard !page.isEmpty, page.count == starts.count, time >= starts[0] - 1 else { return [] }
        let focus = Motion.clamp(
            Motion.advance(starts: starts, at: time, duration: GlobeConfig.turnDuration) { Motion.smooth($0, duration: $1) },
            0, Double(page.count - 1)
        )
        let from = page[Int(focus)], to = page[min(Int(focus) + 1, page.count - 1)]
        let part = focus - focus.rounded(.down)
        let x = from.x + (to.x - from.x) * part, y = from.y + (to.y - from.y) * part
        return page.enumerated().compactMap { position, entry in
            let down = entry.y - y
            guard abs(down) <= GlobeConfig.visible else { return nil }
            let sung = entry.word.start <= time
            let nearness = Motion.clamp(1 - abs(Double(position) - focus) * 1.4)
            let rim = Motion.clamp(1.15 - abs(down) / GlobeConfig.visible)
            return PlacedWord(
                id: "\(entry.line)-\(entry.index)", text: entry.word.text,
                x: (entry.x - x) * GlobeConfig.scale, y: down * GlobeConfig.scale, scale: GlobeConfig.scale * (1 + 0.12 * nearness),
                opacity: rim * (sung ? 0.95 : 0.6), boxed: sung ? nearness : 0,
                faded: sung ? Motion.clamp(abs(down) / 2.5) : 0.55, fill: entry.word.progress(at: time),
                tiltX: 0, tiltY: 0, tiltZ: 0,
                // No icons: the page has no room between words.
                icon: nil, iconLeading: false, age: time - entry.word.start, colorSlot: position
            )
        }
    }
}

/// Wave tuning.
enum WaveConfig {
    static let maxWidth = 11.0
    static let rowHeight = 1.5
    static let scale = 0.85
    /// Seconds a line takes to leave as the next arrives. Sane range: 0.2–0.5.
    static let exitDuration: TimeInterval = 0.3

    /// Slow enough to look smooth at the calm frame rate.
    static func warp(at time: TimeInterval) -> Warp { .wave(height: 0.3, length: 7.5, phase: -time * 1.5) }
}

/// The "Wave" style: the current line on a ribbon rippling past. Coming words wait faintly; each
/// hops up into its box as it's sung.
enum WaveLayout {
    static func words(in lyrics: Lyrics, at time: TimeInterval) -> [PlacedWord] {
        guard let index = lyrics.lineIndex(at: time) else { return [] }
        let line = lyrics.lines[index]
        var placed = line.isGap ? [] : words(of: line, at: time)
        if index > 0, !lyrics.lines[index - 1].isGap, time - line.start < WaveConfig.exitDuration {
            let exit = Motion.smooth(time - line.start, duration: WaveConfig.exitDuration)
            placed += words(of: lyrics.lines[index - 1], at: line.start).map { word in
                var word = word
                word.y -= exit * 1.6
                word.opacity *= (1 - exit) * (1 - exit)
                word.boxed *= 1 - exit
                return word
            }
        }
        return placed
    }

    private static func words(of line: LyricLine, at time: TimeInterval) -> [PlacedWord] {
        let rows = PageLayout.rows(of: line, maxWidth: WaveConfig.maxWidth)
        let arrival = Motion.clamp((time - line.start) / 0.25)
        return rows.enumerated().flatMap { number, row in
            row.map { item in
                let word = item.word
                let sung = word.start <= time
                let next = item.index + 1 < line.words.count ? line.words[item.index + 1].start : .infinity
                let boxed = sung ? 1 - Motion.smooth(time - next, duration: 0.25) : 0
                let pop = Motion.backOut(time - word.start, duration: 0.35, overshoot: 2.2)
                return PlacedWord(
                    id: "\(line.start)-\(item.index)", text: word.text,
                    x: item.x * WaveConfig.scale,
                    y: (Double(number) - Double(rows.count - 1) / 2) * WaveConfig.rowHeight - 0.14 * pop * boxed,
                    scale: WaveConfig.scale * (1 + 0.1 * pop * boxed),
                    opacity: arrival * (sung ? 1 : 0.5), boxed: boxed, faded: sung ? 0 : 0.6,
                    fill: word.progress(at: time), tiltX: 0, tiltY: 0, tiltZ: 0,
                    // No icons: the ribbon has no room between words.
                    icon: nil, iconLeading: false, age: time - word.start,
                    colorSlot: item.index + Int(line.start.rounded())
                )
            }
        }
    }
}

/// The "Spotlight" style: one word at a time, huge. Each slams in as it's sung while the one before
/// flies toward you and fades.
enum SpotlightLayout {
    /// Widest a word may get, in multiples of the base size. Sane range: 7–14.
    static let maxWidth = 10.0
    static let largest = 2.3
    static let exitDuration: TimeInterval = 0.2
    /// Seconds a word stays after it's sung when nothing follows. Sane range: 0.5–3.
    static let linger: TimeInterval = 1.2

    static func words(in entries: [LensLayout.Entry], starts: [TimeInterval], at time: TimeInterval, icons: Bool) -> [PlacedWord] {
        guard let current = starts.lastIndex(where: { $0 <= time }) else { return [] }
        return [current - 1, current].compactMap { position in
            guard position >= 0 else { return nil }
            let entry = entries[position], word = entry.word
            let age = time - word.start
            let icon = icons ? WordIcons.icon(for: word.text) : nil
            let width = GlyphOutlines.outline(for: word.text).width + (icon == nil ? 0.3 : 1.3)
            let fitted = min(largest, maxWidth / max(width, 0.1))
            let jitter = Motion.jitter(Motion.seed(lineStart: entry.lineStart, index: entry.index, salt: 5))
            var scale = fitted * (1.5 - 0.5 * Motion.backOut(age, duration: 0.26, overshoot: 1.8))
            var opacity = Motion.clamp(age / 0.07) * (1 - Motion.smooth(time - word.end - linger, duration: 0.5))
            if position < current {
                let exit = Motion.smooth(time - starts[current], duration: exitDuration)
                guard exit < 1 else { return nil }
                scale *= 1 + 0.9 * exit
                opacity *= 0.35 * (1 - exit)
            }
            guard opacity > 0 else { return nil }
            return PlacedWord(
                id: "\(entry.lineStart)-\(entry.index)", text: word.text, x: 0, y: 0, scale: scale, opacity: opacity,
                boxed: 0, faded: 0, fill: word.progress(at: time), tiltX: 0, tiltY: 8 * jitter, tiltZ: 3 * jitter,
                icon: icon, iconLeading: false, age: age, colorSlot: position
            )
        }
    }
}
