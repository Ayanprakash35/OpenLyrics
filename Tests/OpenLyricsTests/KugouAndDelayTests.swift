import Foundation
import Testing
@testable import OpenLyrics

// Lyric text here is invented for the tests.

@Suite("Kugou KRC")
struct KRCParserTests {
    @Test func wordsAreTimedFromTheLineStart() throws {
        let text = """
        [ti:Harbor Lights]
        [0,2000]<0,400,0>The Tides - <400,600,0>Harbor Lights
        [12000,1800]<0,300,0>Lanterns <300,500,0>on <800,700,0>water
        [14000,900]<0,400,0>Fol<400,500,0>low
        """
        let lyrics = try #require(KRCParser.parse(text, source: "Kugou Music", duration: 200, title: "Harbor Lights", artist: "The Tides"))
        let sung = lyrics.lines.filter { !$0.words.isEmpty }
        // The "Artist - Title" card is dropped.
        #expect(sung.count == 2)
        #expect(sung[0].words.map(\.text) == ["Lanterns", "on", "water"])
        #expect(abs(sung[0].words[1].start - 12.3) < 0.001)
        #expect(abs(sung[0].words[2].end - 13.5) < 0.001)
        #expect(sung[0].hasWordTiming)
        // Syllables with no space between are one word.
        #expect(sung[1].words.map(\.text) == ["Follow"])
        #expect(abs(sung[1].words[0].end - 14.9) < 0.001)
    }

    @Test func decodesTheScrambledDownload() throws {
        let krc = "[1000,500]<0,500,0>Hello"
        let key: [UInt8] = [64, 71, 97, 119, 94, 50, 116, 71, 81, 54, 49, 45, 206, 210, 110, 105]
        let deflated = try #require((Data(krc.utf8) as NSData).compressed(using: .zlib) as Data)
        // A zlib stream: 2-byte header, the raw deflate, then a 4-byte checksum.
        let zlib = Data([0x78, 0x9C]) + deflated + Data([0, 0, 0, 0])
        let scrambled = Data("krc1".utf8) + Data(zlib.enumerated().map { $0.element ^ key[$0.offset % key.count] })
        #expect(KRCParser.decode(scrambled.base64EncodedString()) == krc)
    }
}

@MainActor
@Suite("Timing offsets")
struct TimingOffsetTests {
    private func freshDefaults() -> UserDefaults {
        let name = "openlyrics-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func eachSongKeepsItsOwnNudge() {
        let defaults = freshDefaults()
        let settings = Settings(defaults: defaults)
        #expect(settings.matchOutputDelay)
        settings.nudgeSongOffset(by: 0.1, for: "music|A")
        settings.nudgeSongOffset(by: 0.1, for: "music|A")
        settings.nudgeSongOffset(by: -0.1, for: "music|B")
        let reloaded = Settings(defaults: defaults)
        #expect(abs(reloaded.songOffset(for: "music|A") - 0.2) < 0.001)
        #expect(abs(reloaded.songOffset(for: "music|B") + 0.1) < 0.001)
        #expect(reloaded.songOffset(for: "music|C") == 0)
        reloaded.nudgeSongOffset(by: -0.2, for: "music|A")
        #expect(reloaded.songOffsets["music|A"] == nil)
    }

    @Test func kugouIsSwitchedOnOnceForOldChoices() {
        let defaults = freshDefaults()
        defaults.set(["netease"], forKey: "providers")
        #expect(Settings(defaults: defaults).providers == [.netease, .kugou])
        // Switched off later, it stays off.
        let settings = Settings(defaults: defaults)
        settings.providers.remove(.kugou)
        #expect(Settings(defaults: defaults).providers == [.netease])
    }
}
