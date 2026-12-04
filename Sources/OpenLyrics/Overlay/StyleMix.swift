import Foundation

/// Mix: which of several styles is on screen at a moment, and the one it just took over from.
/// A pure function of the song's timing, like the styles themselves.
enum StyleMix {
    struct Pick: Equatable {
        var current: Settings.Style
        /// The style before, while the hand-over is under way.
        var previous: Settings.Style?
        /// Seconds since the current style took over.
        var since: TimeInterval
    }

    /// Seconds two styles cross-fade at a change. Sane range: 0.2–1.
    static let crossfade: TimeInterval = 0.45
    /// A pause this long between lines starts a new verse. Sane range: 1.5–5.
    static let versePause: TimeInterval = 2.5

    /// The style for `time`. `verses` is each line's verse number (see `verses(of:)`); `track`
    /// seeds the shuffle and the per-song pick.
    static func pick(_ styles: [Settings.Style], every: Settings.MixInterval, shuffle: Bool, lyrics: Lyrics?,
                     verses: [Int], track: String, at time: TimeInterval?) -> Pick? {
        guard let first = styles.first else { return nil }
        guard styles.count > 1 else { return Pick(current: first, previous: nil, since: 100) }
        let order = shuffle ? styles.sorted { seed(track + $0.rawValue) < seed(track + $1.rawValue) } : styles
        if every == .song {
            return Pick(current: order[Int(seed(track) % UInt64(order.count))], previous: nil, since: 100)
        }
        guard let lyrics, let time, let line = lyrics.lineIndex(at: time) else { return Pick(current: order[0], previous: nil, since: 100) }
        let group: Int, firstLine: Int
        switch every {
        case .verse:
            group = line < verses.count ? verses[line] : 0
            firstLine = verses.firstIndex(of: group) ?? 0
        default:
            let size = every == .line ? 1 : every == .twoLines ? 2 : 4
            group = line / size
            firstLine = group * size
        }
        let since = time - lyrics.lines[min(firstLine, lyrics.lines.count - 1)].start
        let current = order[group % order.count]
        let previous = group > 0 ? order[(group - 1) % order.count] : nil
        return Pick(current: current, previous: previous == current ? nil : previous, since: since)
    }

    /// Each line's verse: a new one after an instrumental break or a long pause.
    static func verses(of lyrics: Lyrics) -> [Int] {
        var verse = 0
        var result: [Int] = []
        for (index, line) in lyrics.lines.enumerated() {
            if index > 0 {
                let previous = lyrics.lines[index - 1]
                if (previous.isGap && previous.end - previous.start >= versePause) || line.start - previous.end >= versePause { verse += 1 }
            }
            result.append(verse)
        }
        return result
    }

    private static func seed(_ text: String) -> UInt64 {
        text.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
    }
}
