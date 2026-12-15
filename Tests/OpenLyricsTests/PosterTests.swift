import AppKit
import CoreGraphics
import Foundation
import SwiftUI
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
        #expect(demo.soft.height <= PosterCoverConfig.softPixels)
        #expect(abs(CGFloat(demo.soft.width) / CGFloat(demo.soft.height) - PosterCover.reach) < 0.1)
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

    @Test func aLargerCoverIsTakenOnlyWhenItsTheSamePicture() throws {
        func cover(_ edge: Int, _ left: CGFloat, _ right: CGFloat) throws -> PosterCover {
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let context = try #require(CGContext(data: nil, width: edge, height: edge, bitsPerComponent: 8, bytesPerRow: 0,
                                                 space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.setFillColor(CGColor(srgbRed: left, green: 0.2, blue: 0.3, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: edge, height: edge))
            context.setFillColor(CGColor(srgbRed: right, green: 0.7, blue: 0.1, alpha: 1))
            context.fill(CGRect(x: edge / 2, y: 0, width: edge / 2, height: edge))
            let image = try #require(context.makeImage())
            let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            return try #require(PosterCover(data: png))
        }
        let small = try cover(300, 0.9, 0.1)
        #expect(try cover(1200, 0.9, 0.1).matches(small))
        #expect(try !cover(1200, 0.1, 0.9).matches(small))
    }

    @MainActor @Test func theLockScreenClockLeavesOutAMAndPM() throws {
        let calendar = Calendar.current
        func at(_ hour: Int, _ minute: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: hour, minute: minute)))
        }
        #expect(LockScreenClock.text(try at(13, 5), twentyFourHour: false) == "1:05")
        #expect(LockScreenClock.text(try at(0, 30), twentyFourHour: false) == "12:30")
        #expect(LockScreenClock.text(try at(13, 5), twentyFourHour: true) == "13:05")
    }

    @Test func theGlowTakesTheCoversHuesAtFullBrightness() {
        let dark = ArtworkPalette(primary: PaletteColor(red: 0.2, green: 0.1, blue: 0.05), secondary: PaletteColor(red: 0, green: 0, blue: 0), balance: 0.4)
        let light = dark.asLight
        #expect(light.primary == PaletteColor(red: 1, green: 0.5, blue: 0.25))
        #expect(light.secondary == .white)
        #expect(light.balance == 0.4)
    }

    /// Draws the real overlay at an iPad's size and says whether the poster reaches each corner.
    @MainActor
    private func reachesCorners(_ surface: OverlaySurface, secondDisplay: Bool, fills: Bool = true) throws -> Bool {
        let name = "PosterTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = Settings(defaults: defaults)
        settings.style = .marker
        settings.posterFillsDisplay = fills
        let session = LyricsSession()
        session.begin(Diagnostics.demoTrack)
        session.setLookup(.found(lyrics))
        session.clock = PlaybackClock(sample: .init(state: .playing, trackID: Diagnostics.demoTrack.id, position: 6, duration: 60),
                                      at: ProcessInfo.processInfo.systemUptime)
        let size = NSSize(width: 1180, height: 820)
        let hosting = NSHostingView(rootView: LyricsOverlayView(session: session, settings: settings, surface: surface,
                                                                screenInsets: EdgeInsets(top: 25, leading: 0, bottom: 70, trailing: 0),
                                                                onSecondDisplay: secondDisplay))
        hosting.sizingOptions = []
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.layoutSubtreeIfNeeded()
        let bitmap = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        let right = bitmap.pixelsWide - 4, bottom = bitmap.pixelsHigh - 4
        return [(3, 3), (right, 3), (3, bottom), (right, bottom)].allSatisfy { (bitmap.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? 0) > 0.95 }
    }

    @MainActor @Test func postersFillASecondDisplayButStayACardOnTheMainOne() throws {
        #expect(try reachesCorners(.desktop, secondDisplay: true))
        #expect(try reachesCorners(.lockScreen, secondDisplay: false))
        #expect(try !reachesCorners(.desktop, secondDisplay: false))
        #expect(try !reachesCorners(.desktop, secondDisplay: true, fills: false))
    }

    @MainActor @Test func theCoverStaysUntilTheNextSongsIsReady() {
        let session = LyricsSession()
        session.begin(Diagnostics.demoTrack)
        session.cover = .demo
        session.setLookup(.found(lyrics))
        #expect(!session.isChangingSong)
        session.begin(NowPlayingMonitor.Track(player: .music, id: "next", title: "Next", artist: "Someone", album: ""))
        #expect(session.cover != nil)
        #expect(session.isChangingSong && !session.hasSyncedLyrics)
        session.setLookup(.notFound)
        #expect(!session.isChangingSong)
        // The player stopped: nothing to carry over to.
        session.begin(nil)
        #expect(session.cover == nil)
    }

    @MainActor @Test func thePageClockRunsOnBetweenSongsAndStopsWithThem() {
        let clock = PageClock()
        #expect(clock.advance(to: 100, isRunning: true) == 0)
        #expect(abs(clock.advance(to: 100.05, isRunning: true) - 0.05) < 1e-9)
        #expect(abs(clock.advance(to: 160, isRunning: false) - 0.05) < 1e-9)
        #expect(abs(clock.advance(to: 200, isRunning: true) - 0.05) < 1e-9)
        #expect(abs(clock.advance(to: 200.1, isRunning: true) - 0.15) < 1e-9)
    }

    @MainActor @Test func aPageFadesIntoADifferentOneOnly() {
        let turn = PageTurn()
        let marker = LyricsPage(style: .marker), cascade = LyricsPage(style: .cascade)
        // Nothing was up before the first page.
        #expect(turn.turn(to: marker, at: 10).from == nil)
        let changed = turn.turn(to: .cover, at: 10.1)
        #expect(changed.from == marker && changed.since == 0)
        #expect(abs(turn.turn(to: .cover, at: 10.3).since - 0.2) < 1e-9)
        // Cascade's words come and go over the same cover.
        #expect(turn.turn(to: cascade, at: 10.4).from == nil)
        // Hidden for a while: the old page isn't there to fade from.
        #expect(turn.turn(to: marker, at: 60).from == nil)
    }

    /// Whether a song without words covers the whole surface, with only its cover there to draw.
    @MainActor private func wordlessFills(_ style: LyricsPage.Style, _ surface: OverlaySurface, on: Bool = true, cover: Bool = true,
                                              lookup: LyricsLookup = .found(Lyrics(kind: .instrumental, lines: [], plainText: nil, source: ""))) throws -> Bool {
        let name = "openlyrics-instrumental-test"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = Settings(defaults: defaults), session = LyricsSession()
        settings.style = style
        settings.wordlessCovers = on
        session.begin(Diagnostics.demoTrack)
        if cover { session.cover = .demo }
        session.setLookup(lookup)
        #expect(session.isWordless && !session.hasSyncedLyrics)
        let hosting = NSHostingView(rootView: LyricsOverlayView(session: session, settings: settings, surface: surface))
        hosting.frame = NSRect(x: 0, y: 0, width: 800, height: 520)
        hosting.layoutSubtreeIfNeeded()
        let bitmap = try #require(hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds))
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        let right = bitmap.pixelsWide - 4, bottom = bitmap.pixelsHigh - 4
        return [(3, 3), (right, 3), (3, bottom), (right, bottom)].allSatisfy { (bitmap.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? 0) > 0.95 }
    }

    @MainActor @Test func aSongWithoutWordsFillsTheLockScreenWithItsCoverInAnyStyle() throws {
        #expect(try wordlessFills(.cascade, .lockScreen))
        #expect(try wordlessFills(.stack, .lockScreen))
        #expect(try !wordlessFills(.stack, .desktop))
        #expect(try !wordlessFills(.stack, .lockScreen, on: false))
        #expect(try !wordlessFills(.stack, .lockScreen, cover: false))
        // So does a song nobody has timed lyrics for.
        #expect(try wordlessFills(.stack, .lockScreen, lookup: .notFound))
        #expect(try wordlessFills(.cascade, .lockScreen, lookup: .unavailable))
        #expect(try wordlessFills(.cascade, .lockScreen, lookup: .found(Lyrics(kind: .unsynced, lines: [], plainText: "Words", source: ""))))
    }

    @MainActor @Test func aWordIsDrawnOnceAndKeptAWhile() throws {
        let pictures = CascadeWordPictures()
        let first = try #require(pictures.picture(of: "Lantern", icon: nil, font: 80, scale: 2))
        #expect(pictures.picture(of: "Lantern", icon: nil, font: 80, scale: 2)?.word == first.word)
        #expect(first.size.width > first.size.height && first.size.height > 80)
        let withIcon = try #require(pictures.picture(of: "Lantern", icon: "lightbulb.fill", font: 80, scale: 2))
        #expect(withIcon.size.width > first.size.width + 40)
        for number in 0..<CascadeWordPictures.limit { _ = pictures.picture(of: "Word\(number)", icon: nil, font: 20, scale: 1) }
        #expect(pictures.count == CascadeWordPictures.limit)
    }
}
