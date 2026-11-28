import Foundation

/// Lyrics and colors for the demos (written for OpenLyrics, not from any song): the Mac's
/// `--demo` and snapshots, and the iPad app's demo.
enum DemoContent {
    /// Lyrics written for the demo (not from any song), word-timed so every effect shows.
    static let lyrics: Lyrics = {
        let lines: [(TimeInterval, String)] = [
            (1.0, "Every word lights up the moment it is sung"),
            (5.0, "Colors borrowed from the cover on the screen"),
            (9.0, "Angels floating by you, never in your way"),
            (13.0, "Even on the lock screen while the music plays"),
            (17.5, ""),
            (23.0, "OpenLyrics, word by word"),
        ]
        var raw: [LyricLine] = []
        for (index, (start, text)) in lines.enumerated() {
            let end = index + 1 < lines.count ? lines[index + 1].0 : start + 4
            let words = WordTiming.estimate(WordTiming.tokenize(text), start: start, end: end)
            raw.append(LyricLine(start: start, end: end, words: words, hasWordTiming: !words.isEmpty))
        }
        return Lyrics.synced(lines: raw, source: "OpenLyrics demo", duration: 28)!
    }()

    /// Lyrics written to set off the effects (not from any song): rain, a car, a bridge that
    /// becomes a constellation, and a flag under the right title.
    static let sceneLyrics: Lyrics = {
        let lines: [(TimeInterval, String)] = [
            (1.0, "Rain keeps tapping on the window pane"),
            (5.0, "Rolling in a Cadillac across the town"),
            (9.0, "Meet me on the bridge above the river"),
            (12.0, "Every word we said becomes a light"),
            (15.0, "Lines between them drawing out the way"),
            (18.0, "Holding on until the morning comes"),
            (21.0, "Viva the summer, viva the sound"),
        ]
        var raw: [LyricLine] = []
        for (index, (start, text)) in lines.enumerated() {
            let end = index + 1 < lines.count ? lines[index + 1].0 : start + 4
            let words = WordTiming.estimate(WordTiming.tokenize(text), start: start, end: end)
            raw.append(LyricLine(start: start, end: end, words: words, hasWordTiming: !words.isEmpty))
        }
        return Lyrics.synced(lines: raw, source: "OpenLyrics demo", duration: 26)!
    }()

    /// A green and blue cover, the kind of artwork the gradients are made for.
    static let accents = [
        PaletteColor(red: 0.42, green: 0.92, blue: 0.55),
        PaletteColor(red: 0.30, green: 0.62, blue: 1.0),
        PaletteColor(red: 0.20, green: 0.80, blue: 0.82),
    ]
}
