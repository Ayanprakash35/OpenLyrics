import Foundation
import Testing
@testable import OpenLyrics

// Lyric text here is invented for the tests.

@Suite("Mix")
struct MixTests {
    private let lyrics = DemoContent.lyrics
    private let styles: [Settings.Style] = [.stack, .lens, .codestyle]

    private func pick(_ every: Settings.MixInterval, shuffle: Bool = false, track: String = "a", at time: TimeInterval) -> StyleMix.Pick? {
        StyleMix.pick(styles, every: every, shuffle: shuffle, lyrics: lyrics, verses: StyleMix.verses(of: lyrics), track: track, at: time)
    }

    @Test func everyLineMovesToTheNextStyle() throws {
        let lines = lyrics.lines.indices.filter { !lyrics.lines[$0].isGap }.prefix(3)
        let picks = try lines.map { try #require(pick(.line, at: lyrics.lines[$0].start + 0.1)) }
        #expect(picks.map(\.current) == [styles[lines[lines.startIndex] % 3], styles[lines[lines.startIndex + 1] % 3], styles[lines[lines.startIndex + 2] % 3]])
        // Just after a change, the style before is fading out.
        #expect(picks[1].previous != nil && picks[1].since < StyleMix.crossfade)
    }

    @Test func everyTwoLinesHoldsAStyleForTwoLines() throws {
        let first = try #require(pick(.twoLines, at: lyrics.lines[0].start + 0.1))
        let second = try #require(pick(.twoLines, at: lyrics.lines[1].start + 0.1))
        let third = try #require(pick(.twoLines, at: lyrics.lines[2].start + 0.1))
        #expect(first.current == second.current)
        #expect(third.current != second.current)
        #expect(second.previous == nil)
    }

    @Test func everySongPicksOneStyleWithNoChanges() {
        let early = pick(.song, at: 2), late = pick(.song, at: 20)
        #expect(early?.current == late?.current)
        #expect(early?.previous == nil)
    }

    @Test func shuffleOrdersDifferentlyBySongButStaysSteady() {
        let a = pick(.line, shuffle: true, track: "song one", at: 1.1)?.current
        #expect(a == pick(.line, shuffle: true, track: "song one", at: 1.1)?.current)
        let orders = Set(["one", "two", "three", "four", "five"].compactMap { pick(.line, shuffle: true, track: $0, at: 1.1)?.current })
        #expect(orders.count > 1)
    }

    @Test func versesBreakAtLongPauses() {
        let verses = StyleMix.verses(of: lyrics)
        #expect(verses.first == 0)
        #expect(verses.last ?? 0 > 0)
        #expect(zip(verses, verses.dropFirst()).allSatisfy { $1 - $0 <= 1 })
    }

    @Test func oneStyleIsNoMix() {
        let single = StyleMix.pick([.web], every: .line, shuffle: false, lyrics: lyrics, verses: [], track: "", at: 5)
        #expect(single?.current == .web && single?.previous == nil)
    }
}
