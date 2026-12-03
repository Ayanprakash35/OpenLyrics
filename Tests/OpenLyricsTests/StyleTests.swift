import CoreGraphics
import Foundation
import Testing
@testable import OpenLyrics

@Suite("Bending styles")
struct StyleTests {
    private let lyrics = DemoContent.lyrics
    private var script: StyleScript { StyleScript(lyrics: lyrics, scenes: .empty) }

    @Test func fisheyeMagnifiesTheMiddleAndNeverCrossesTheRim() {
        let lens = Warp.fisheye(halfWidth: 3, halfHeight: 2, zoom: 1.7)
        #expect(abs(lens.magnification(at: .zero) - 1.7) < 0.05)
        #expect(lens.magnification(at: CGPoint(x: 2.5, y: 0)) < 0.7)
        var last = -1.0
        for x in stride(from: 0.0, through: 60, by: 0.5) {
            let bent = lens.apply(CGPoint(x: x, y: 0)).x
            #expect(bent > last && bent < 3)
            last = bent
        }
    }

    @Test func wordsInEveryScriptHaveOutlines() {
        for word in ["light", "दिल", "雨", "사랑", "ночь"] {
            let outline = GlyphOutlines.outline(for: word)
            #expect(outline.width > 0.3, "\(word)")
            #expect(!outline.elements.isEmpty, "\(word)")
        }
    }

    @Test func rowsKeepEveryWordWithinTheWidth() {
        for line in lyrics.lines where !line.isGap {
            let rows = PageLayout.rows(of: line, maxWidth: 6)
            #expect(rows.flatMap { $0.map(\.index) } == Array(line.words.indices))
            for row in rows where row.count > 1 {
                for item in row { #expect(abs(item.x) + GlyphOutlines.outline(for: item.word.text).width / 2 <= 3.001) }
            }
        }
    }

    @Test func constellationsCoverTheWholeSongWithoutOverlapping() {
        let script = script
        #expect(script.chapters.flatMap(\.nodes).map(\.start) == script.starts)
        for (chapter, next) in zip(script.chapters, script.chapters.dropFirst()) {
            #expect(chapter.event.end < next.event.start)
        }
        for start in script.starts { #expect(script.chapter(at: start + 0.01) != nil) }
    }

    @Test func theSungWordIsBoxedOrAloneInEachStyle() throws {
        let script = script
        for position in [2, 9, 20] {
            let word = script.entries[position].word
            let time = word.start + min(0.3, (word.end - word.start) * 0.9)
            let globe = GlobeLayout.words(on: script.page, starts: script.starts, at: time)
            #expect(globe.max { $0.boxed < $1.boxed }?.text == word.text)
            #expect(WaveLayout.words(in: lyrics, at: time).filter { $0.boxed > 0.9 }.contains { $0.text == word.text })
            let spotlight = SpotlightLayout.words(in: script.entries, starts: script.starts, at: time, icons: false)
            #expect(spotlight.last?.text == word.text)
        }
    }

    @Test func nothingBeforeTheSongStarts() {
        #expect(GlobeLayout.words(on: script.page, starts: script.starts, at: -5).isEmpty)
        #expect(SpotlightLayout.words(in: script.entries, starts: script.starts, at: 0, icons: true).isEmpty)
        #expect(script.chapter(at: 0) == nil)
    }

    @MainActor @Test func everyMovingStyleIsInTheMenu() {
        #expect(Set(Settings.Style.allCases.compactMap(\.kinetic)) == Set(KineticStyle.allCases))
        #expect(Settings.Style.lines.kinetic == nil)
    }
}
