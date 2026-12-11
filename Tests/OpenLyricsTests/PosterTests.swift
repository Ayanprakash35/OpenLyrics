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
}
