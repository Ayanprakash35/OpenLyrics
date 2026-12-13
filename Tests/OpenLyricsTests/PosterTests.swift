import CoreGraphics
import Foundation
import Testing
@testable import OpenLyrics

@Suite("Posters")
struct PosterTests {
    private let lyrics = DemoContent.lyrics
    private var script: StyleScript { StyleScript(lyrics: lyrics, scenes: .empty) }

    @Test func phrasesSplitEvenlyAndPreferCommas() {
        #expect(PosterTiming.phrases(3, most: 4, texts: ["a", "b", "c"]) == [0..<3])
        #expect(PosterTiming.phrases(8, most: 4, texts: Array(repeating: "w", count: 8)) == [0..<4, 4..<8])
        // A comma one word off the even break wins.
        let texts = ["one", "two", "three,", "four", "five", "six", "seven"]
        #expect(PosterTiming.phrases(7, most: 4, texts: texts) == [0..<3, 3..<7])
        #expect(PosterTiming.phrases(0, most: 4, texts: []).isEmpty)
    }

    @Test func tickerPairsNeverCrossALineOrAComma() {
        let ticker = script.ticker
        #expect(!ticker.groups.isEmpty)
        let covered = ticker.groups.flatMap { Array($0.words) }
        #expect(covered == Array(0..<ticker.entries.count))
        for group in ticker.groups {
            #expect(group.words.count <= TickerConfig.groupWords)
            let lines = Set(group.words.map { ticker.entries[$0].line })
            #expect(lines.count == 1)
            for index in group.words.dropLast() { #expect(!ticker.entries[index].word.text.hasSuffix(",")) }
        }
    }

    @Test func billboardBlocksFitTheCard() {
        let billboard = script.billboard
        #expect(!billboard.blocks.isEmpty)
        for block in billboard.blocks {
            #expect(block.words.count <= BillboardConfig.blockWords)
            #expect(block.type <= BillboardConfig.largest)
            let rows = (block.row.max() ?? 0) + 1
            #expect(CGFloat(rows) * block.type * BillboardConfig.leading <= PosterConfig.aspect * BillboardConfig.fitHeight + 0.001)
            for row in 0..<rows {
                let members = block.row.indices.filter { block.row[$0] == row }
                let width = members.reduce(CGFloat(0)) { $0 + block.widths[$1] } + CGFloat(members.count - 1) * block.space
                #expect(width <= BillboardConfig.fitWidth + 0.001)
            }
            #expect(block.end > block.start)
        }
    }

    @Test func markerPhrasesCoverTheSongInOrder() {
        let marker = script.marker
        let covered = marker.chunks.flatMap { Array($0.words) }
        #expect(covered == Array(0..<marker.entries.count))
        let ordered = zip(marker.chunks, marker.chunks.dropFirst()).allSatisfy { $0.start <= $1.start }
        #expect(ordered)
        for chunk in marker.chunks {
            #expect(chunk.words.count <= MarkerConfig.phraseWords)
            #expect(chunk.before.hasSuffix(". "))
            #expect(chunk.above.count == MarkerConfig.rowsAround && chunk.below.count == MarkerConfig.rowsAround)
        }
        // The page before the first phrase, and each phrase from just before its first word.
        #expect(marker.chunk(at: 0) == 0)
        if marker.chunks.count > 1 {
            #expect(marker.chunk(at: marker.chunks[1].start) == 1)
        }
    }

    @Test func postersOwnTheirLookAndHaveTheirOwnGroup() {
        let posters = KineticStyle.allCases.filter { $0.category == .posters }
        #expect(posters == [.cascade, .cascadeNight, .marker, .ticker, .billboard])
        let own = posters.allSatisfy(\.ownsLook)
        #expect(own)
    }

    @Test func cascadeCameraOnlyMovesForwardAndLandsOnEachWord() {
        let starts = script.starts
        var last = CoverCascadePath.position(at: 0, starts: starts)
        #expect(last == -1)
        for step in 1...(26 * 120) {
            let now = CoverCascadePath.position(at: Double(step) / 120, starts: starts)
            #expect(now >= last - 0.0001)
            // Never a jump: even the quickest move takes several frames.
            #expect(now - last < 0.5)
            last = now
        }
        // Once there, it's on the word and stays short of the next however long it's held.
        #expect(abs(CoverCascadePath.position(at: 100, starts: [1, 2, 3]) - 2) <= CoverCascadeConfig.creep + 0.0001)
        #expect(CoverCascadePath.position(at: 1.4, starts: [1, 60]) >= 0)
    }

    @Test func cascadeWordsWaitOnTheirOwnSidesAndFlyPast() {
        let size = CGSize(width: 1500, height: 900)
        func center(_ distance: Double, _ side: CGFloat) -> CGPoint { CoverCascadeView.center(distance: distance, side: side, width: 400, size: size) }
        // Waiting, the two sides never overlap: each word's inner edge stops at the middle.
        for distance in [2.0, 3, 4] {
            let half = 200 / CGFloat(distance)
            #expect(center(distance, -1).x + half <= 750)
            #expect(center(distance, 1).x - half >= 750)
        }
        // Nearer is lower, and the sung word sits around the middle of the screen.
        #expect(center(3, 1).y < center(2, 1).y && center(2, 1).y < center(1, 1).y)
        #expect((400...600).contains(center(1, 1).y))
        #expect(center(0.3, 1).y > size.height)
        #expect(CoverCascadeView.strength(1) == 1 && CoverCascadeView.strength(6) == 0 && CoverCascadeView.strength(CoverCascadeConfig.nearest) == 0)
    }

    @Test func coversAreReadyToFillAScreen() throws {
        let demo = try #require(PosterCover.demo)
        #expect(demo.sharp != nil)
        #expect(demo.soft.width <= PosterCoverConfig.softPixels)
        #expect((0...1).contains(demo.brightness))
        #expect(PosterCover(data: Data("not a picture".utf8)) == nil)
        // Without a cover: its colors, made once.
        let red = PaletteColor(red: 0.9, green: 0.2, blue: 0.2), gold = PaletteColor(red: 0.9, green: 0.7, blue: 0.2)
        let colors = try #require(PosterCover.colors(red, gold))
        #expect(colors.sharp == nil)
        #expect(PosterCover.colors(red, gold) === colors)
    }

    @Test func cascadeIconsSkipTheLittleWords() {
        #expect(CoverCascadeIcons.icon(for: "you,") == nil)
        #expect(CoverCascadeIcons.icon(for: "Me") == nil)
        #expect(CoverCascadeIcons.icon(for: "lights") != nil)
    }
}
