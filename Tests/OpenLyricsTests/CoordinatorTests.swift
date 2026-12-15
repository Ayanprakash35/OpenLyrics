import AppKit
import Foundation
import Testing
@testable import OpenLyrics

/// The app's real coordinator, following a pretend player with pretend lyrics services. Nothing shows
/// on screen: both surfaces are off.
@Suite("Songs without lyrics, from player to screen", .serialized)
@MainActor
struct CoordinatorTests {
    private struct Player: NowPlayingQuerying {
        let cover: Data?
        let track = Diagnostics.demoTrack

        func state(of player: NowPlayingMonitor.Player, mayPrompt: Bool) async -> NowPlayingMonitor.QueryResult {
            player == track.player ? .snapshot(.init(state: .playing, track: track)) : .notRunning
        }
        func musicArtwork(expecting trackID: String) async -> NowPlayingMonitor.ArtworkFetch { cover.map { .image($0) } ?? .unavailable }
        func position(of player: NowPlayingMonitor.Player) async -> NowPlayingMonitor.PositionResult {
            .sample(.init(state: .playing, trackID: track.id, position: 10, duration: 200))
        }
    }

    private struct Service: LyricsProvider {
        let id = LyricsProviderID.lrclib
        let answer: Result<ProviderMatch?, ProviderError>
        func lyrics(for query: TrackQuery) async throws(ProviderError) -> ProviderMatch? { try answer.get() }
    }

    /// Large enough that no better one is looked up in the store.
    private func cover() throws -> Data {
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 1200, bitsPerSample: 8, samplesPerPixel: 4,
                                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.systemTeal.setFill()
        NSRect(x: 0, y: 0, width: 1200, height: 1200).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    private func showsSomething(answer: Result<ProviderMatch?, ProviderError>, wanted: Bool = true) async throws -> (shows: Bool, state: String) {
        let name = "openlyrics-coordinator-test"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = Settings(defaults: defaults)
        settings.showOnLockScreen = false
        settings.showOnDesktop = false
        settings.reactToMusic = false
        settings.motionCovers = false
        settings.wordlessCovers = wanted
        let player = Player(cover: try cover())
        let monitor = NowPlayingMonitor(scripts: player, checkRunning: { asked, _ in asked == player.track.player }, observesPlayers: false)
        let coordinator = LyricsCoordinator(settings: settings, scripts: player, monitor: monitor,
                                            service: LyricsService(providers: [Service(answer: answer)], cache: nil))
        coordinator.start()
        defer { coordinator.stop() }
        for _ in 0..<400 where !coordinator.session.isWordless || coordinator.session.cover == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(coordinator.session.cover != nil && coordinator.session.isPlaying)
        return (coordinator.hasSomethingToShow, "\(coordinator.session.lookupState)")
    }

    @Test func theCoverShowsWhenNobodyHasTheLyrics() async throws {
        let result = try await showsSomething(answer: .success(nil))
        #expect(result.shows && result.state == "notFound")
    }

    @Test func theCoverShowsWhenTheServicesCantBeReached() async throws {
        let result = try await showsSomething(answer: .failure(.unreachable))
        #expect(result.shows && result.state == "unavailable")
    }

    @Test func nothingShowsWithTheCoverTurnedOff() async throws {
        #expect(try await !showsSomething(answer: .success(nil), wanted: false).shows)
    }

    @Test func theMacIsFreeToSleepUnlessAskedOtherwise() throws {
        let name = "openlyrics-awake-test"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(!Settings(defaults: defaults).keepAwakeWhenLocked)
        Settings(defaults: defaults).keepAwakeWhenLocked = true
        #expect(Settings(defaults: defaults).keepAwakeWhenLocked)
    }
}
