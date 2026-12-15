import AppKit
import Combine
import os

/// Coordinator tuning.
enum CoordinatorConfig {
    /// Seconds the last song's cover may stay while the next one's is fetched. Sane range: 3–10.
    static let coverWait: TimeInterval = 5
    /// A cover narrower than this, in pixels, is looked up larger for the Cascade poster.
    static let sharpCoverPixels = 1000
    /// Seconds to wait for the first position sample, which brings the track's length, before
    /// looking lyrics up without it. The length tells recordings of one song apart.
    /// Sane range: 0.5–3.
    static let durationWait: TimeInterval = 1.5
    /// Seconds before trying again when no lyrics provider could be reached. Sane range: 15–120.
    static let retryAfterUnavailable: TimeInterval = 30
}

/// Connects the parts: what's playing (`NowPlayingMonitor`) and where (`PositionTracker`), the
/// track's lyrics (`LyricsService`) and colors (`ColorExtractor`), into the `LyricsSession` the
/// overlay draws; and where the overlay shows, from the settings and the lock state.
@MainActor
final class LyricsCoordinator {
    let settings: Settings
    let session = LyricsSession()
    let overlay: OverlayController
    private let logger = Logger(subsystem: "com.openlyrics.app", category: "Coordinator")
    private let monitor: NowPlayingMonitor
    private let tracker: PositionTracker
    private let service: LyricsService
    private let screenSession = ScreenSessionMonitor()
    private let screenAwake = ScreenAwake()
    private let reactor = MusicReactor()
    private var lookupTask: Task<Void, Never>?
    private var durationWait: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var coverWait: Task<Void, Never>?
    /// The track the cover on screen belongs to; the last one's stays until the next is ready.
    private var coverIdentity: String?
    private var improveTask: Task<Void, Never>?
    /// The track whose cover has been looked up larger and moving.
    private var improvedIdentity: String?
    /// The track whose lookup has started, so each track is looked up once.
    private var lookedUpIdentity: String?
    private var cancellables: Set<AnyCancellable> = []

    private(set) var nowPlaying: NowPlayingMonitor.Status = .stopped
    /// Main actor, whenever something the status menu shows changes.
    var onChange: (() -> Void)?

    init(settings: Settings, scripts: any NowPlayingQuerying = NowPlayingScriptRunner(), monitor: NowPlayingMonitor? = nil,
         service: LyricsService = LyricsService()) {
        self.settings = settings
        self.service = service
        self.monitor = monitor ?? NowPlayingMonitor(scripts: scripts)
        tracker = PositionTracker(scripts: scripts)
        let reactor = self.reactor
        overlay = OverlayController(session: session, settings: settings, audio: { reactor.snapshot() })
    }

    func start() {
        monitor.players = settings.players
        monitor.onStatusChange = { [weak self] in self?.handle($0) }
        monitor.onArtwork = { [weak self] track, data in self?.handleArtwork(for: track, data: data) }
        tracker.onClockChange = { [weak self] in self?.handleClock($0) }
        screenSession.onChange = { [weak self] _, _ in self?.refreshOverlay() }
        overlay.onPreviewChange = { [weak self] in self?.refreshOverlay() }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.overlay.rebuildForScreens() }
        }
        settings.$players.dropFirst().removeDuplicates().sink { [weak self] players in
            self?.monitor.players = players
        }.store(in: &cancellables)
        settings.$providers.dropFirst().removeDuplicates().sink { [weak self] _ in
            // Published in willSet: read the new set once it's stored.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.reloadLyrics(bypassCache: true) } }
        }.store(in: &cancellables)
        settings.$displayID.dropFirst().removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.overlay.rebuildForScreens() } }
        }.store(in: &cancellables)
        settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated {
                self?.refreshOverlay()
                // Cascade may just have been picked.
                self?.improveCover()
            } }
        }.store(in: &cancellables)
        settings.$motionCovers.dropFirst().removeDuplicates().sink { [weak self] _ in
            MainActor.assumeIsolated { self?.improvedIdentity = nil }
        }.store(in: &cancellables)

        if Diagnostics.isDemo {
            startDemo()
        } else {
            monitor.start()
        }
        refreshOverlay()
    }

    /// Plays the built-in demo lyrics on a loop instead of following a player.
    private func startDemo() {
        logger.notice("Demo mode")
        let track = Diagnostics.demoTrack
        nowPlaying = .playing(track)
        session.begin(track)
        session.setLookup(.found(Diagnostics.demoLyrics))
        session.palette = Diagnostics.demoPalette
        session.accents = Diagnostics.demoAccents
        session.isPlaying = true
        restartDemoClock()
        Timer.scheduledTimer(withTimeInterval: Diagnostics.demoDuration, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.restartDemoClock() }
        }
        onChange?()
    }

    private func restartDemoClock() {
        let sample = NowPlayingMonitor.PositionSample(
            state: .playing, trackID: Diagnostics.demoTrack.id, position: 0, duration: Diagnostics.demoDuration
        )
        session.clock = PlaybackClock(sample: sample, at: ProcessInfo.processInfo.systemUptime)
    }

    func stop() {
        monitor.stop()
        tracker.stop()
        reactor.shutdown()
        screenAwake.setHeld(false)
    }

    /// Turns music reactions on, asking macOS for audio capture access first if needed. Without
    /// access, explains where to allow it and leaves the setting off.
    func enableMusicReactions() {
        Task { [weak self] in
            guard let self else { return }
            // A process tap asks for access itself when it first starts.
            let granted = self.reactor.hasAccess ? true : await self.reactor.requestAccess()
            if granted {
                self.settings.reactToMusic = true
                self.refreshOverlay()
                return
            }
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "Allow OpenLyrics to hear your Mac's sound"
            alert.informativeText = """
                To move with the music, OpenLyrics listens to your Mac's sound output (never the \
                microphone or the screen's contents). Turn OpenLyrics on under Screen & System Audio \
                Recording in System Settings, then quit and reopen OpenLyrics.

                While it listens, macOS counts OpenLyrics as recording the screen, so Apple Music may \
                pause for a moment when you lock or unlock your Mac.
                """
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn { MusicReactor.openAccessSettings() }
        }
    }

    /// Asks the players again (after granting Automation access in System Settings).
    func refreshNowPlaying() {
        monitor.refresh()
    }

    /// Looks the current track's lyrics up again, skipping the cache when `bypassCache`.
    func reloadLyrics(bypassCache: Bool) {
        guard let track = session.track else { return }
        lookedUpIdentity = track.identity
        lookUp(track, bypassCache: bypassCache)
    }

    func clearLyricsCache() {
        Task { await service.clearCache() }
        session.film = nil
        improvedIdentity = nil
        MotionCover.clearCache()
    }

    func previewLockScreen() {
        overlay.previewLockScreen()
    }

    var lockScreenAvailable: Bool { overlay.lockSpace.isAvailable }

    // MARK: - Now playing

    private func handle(_ status: NowPlayingMonitor.Status) {
        nowPlaying = status
        switch status {
        case .playing(let track):
            if session.track?.identity != track.identity {
                begin(track)
            }
            session.isPlaying = true
            tracker.follow(track, isPlaying: true)
        case .notPlaying:
            session.isPlaying = false
            tracker.follow(session.track, isPlaying: false)
        case .noPlayer, .stopped, .notAuthorized:
            session.isPlaying = false
            tracker.stop()
            if session.track != nil { begin(nil) }
        }
        refreshOverlay()
        onChange?()
    }

    private func begin(_ track: NowPlayingMonitor.Track?) {
        lookupTask?.cancel()
        durationWait?.cancel()
        retryTask?.cancel()
        lookedUpIdentity = nil
        session.begin(track)
        coverWait?.cancel()
        guard let track else { return }
        // Some tracks' artwork never comes: don't leave the last song's up.
        coverWait = Task { [weak self] in
            try? await Task.sleep(for: .seconds(CoordinatorConfig.coverWait))
            guard !Task.isCancelled, let self, self.coverIdentity != track.identity else { return }
            self.session.cover = nil
            self.session.film = nil
            self.refreshOverlay()
        }
        logger.info("New track on \(track.player.displayName, privacy: .public)")
        durationWait = Task { [weak self] in
            try? await Task.sleep(for: .seconds(CoordinatorConfig.durationWait))
            guard !Task.isCancelled else { return }
            self?.lookUpIfNeeded(withoutLength: true)
        }
    }

    private func handleClock(_ clock: PlaybackClock) {
        guard let track = session.track, track.id.isEmpty || clock.trackID.isEmpty || clock.trackID == track.id else { return }
        session.clock = clock
        lookUpIfNeeded(withoutLength: false)
    }

    private func lookUpIfNeeded(withoutLength: Bool) {
        guard let track = session.track, lookedUpIdentity != track.identity else { return }
        guard withoutLength || session.clock?.duration != nil else { return }
        lookedUpIdentity = track.identity
        durationWait?.cancel()
        lookUp(track, bypassCache: false)
    }

    private func lookUp(_ track: NowPlayingMonitor.Track, bypassCache: Bool) {
        lookupTask?.cancel()
        retryTask?.cancel()
        guard !track.title.trimmingCharacters(in: .whitespaces).isEmpty else {
            session.setLookup(.notFound)
            onChange?()
            return
        }
        let query = TrackQuery(title: track.title, artist: track.artist, album: track.album, duration: session.clock?.duration)
        let providers = settings.providers
        let service = self.service
        session.setSearching()
        onChange?()
        lookupTask = Task { [weak self] in
            let result = await service.lookup(query, using: providers, bypassCache: bypassCache)
            guard !Task.isCancelled, let self, self.session.track?.identity == track.identity else { return }
            self.session.setLookup(result)
            self.refreshOverlay()
            self.improveCover()
            self.onChange?()
            if result == .unavailable { self.scheduleRetry(for: track) }
        }
    }

    private func scheduleRetry(for track: NowPlayingMonitor.Track) {
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(CoordinatorConfig.retryAfterUnavailable))
            guard !Task.isCancelled, let self, self.session.track?.identity == track.identity,
                  self.session.lookupState == .unavailable else { return }
            self.lookUp(track, bypassCache: true)
        }
    }

    // MARK: - Colors

    private func handleArtwork(for track: NowPlayingMonitor.Track, data: Data?) {
        guard session.track?.identity == track.identity else { return }
        Task { [weak self] in
            // Music hands scripts no artwork for streamed Apple Music tracks: find the cover in
            // the iTunes catalog instead.
            var cover = data
            var found: ArtworkLookup.Found?
            if cover == nil, !track.artist.isEmpty {
                found = await ArtworkLookup.find(artist: track.artist, album: track.album, title: track.title)
                cover = found?.cover
            }
            guard let self, self.session.track?.identity == track.identity else { return }
            guard let cover else {
                self.logger.info("No artwork for this track; using the standard colors")
                self.session.palette = .fallback
                self.session.accents = []
                self.session.artwork = nil
                self.session.cover = nil
                self.session.film = nil
                self.coverIdentity = track.identity
                self.refreshOverlay()
                return
            }
            let shown = self.session.cover
            let (result, page, isSame) = await Task.detached(priority: .utility) { () -> (ColorExtractor.Result?, PosterCover?, Bool) in
                let page = PosterCover(data: cover)
                // Another song off the same album: its cover, and the film playing on it, stay.
                let isSame = page.flatMap { page in shown.map { page.matches($0) } } ?? false
                return (ColorExtractor.extract(fromImageData: cover), page, isSame)
            }.value
            guard self.session.track?.identity == track.identity else { return }
            self.session.artwork = NSImage(data: cover)
            self.coverIdentity = track.identity
            if !isSame || self.session.cover == nil {
                self.session.cover = page
                self.session.film = nil
            }
            self.session.palette = result?.palette ?? .fallback
            self.session.accents = result?.accents ?? []
            self.logger.info("Colors from \(data == nil ? "the iTunes catalog" : "the player", privacy: .public): \(result?.accents.count ?? 0, privacy: .public) accents")
            self.refreshOverlay()
            self.improvedIdentity = nil
            self.improveCover(found: found)
        }
    }

    /// Makes Cascade's cover better than what the player gave, once a song: players often hand over
    /// 300 to 640 pixels, which looks soft as tall as a screen, and some albums have a moving cover.
    /// Both come from the store, and only while Cascade is in use or a cover stands in for lyrics.
    private func improveCover(found: ArtworkLookup.Found? = nil) {
        let usesCascade = settings.mixEnabled ? settings.mixStyles.contains(.cascade) : settings.style == .cascade
        let showsCoverOnly = settings.wordlessCovers && session.isWordless
        guard usesCascade || showsCoverOnly, let track = session.track, coverIdentity == track.identity, let page = session.cover, !track.artist.isEmpty, improvedIdentity != track.identity else { return }
        let isSmall = (page.sharp?.width ?? 0) < CoordinatorConfig.sharpCoverPixels
        guard isSmall || settings.motionCovers else { return }
        improvedIdentity = track.identity
        improveTask?.cancel()
        improveTask = Task { [weak self] in
            var match = found
            if match == nil { match = await ArtworkLookup.find(artist: track.artist, album: track.album, title: track.title) }
            guard let match, !Task.isCancelled else { return }
            // Only ever the same picture: another edition's cover, moving or not, would be wrong.
            let (larger, same) = await Task.detached(priority: .utility) { () -> (PosterCover?, Bool) in
                guard let store = PosterCover(data: match.cover), store.matches(page) else { return (nil, false) }
                return ((store.sharp?.width ?? 0) > (page.sharp?.width ?? 0) ? store : nil, true)
            }.value
            guard let self, same, !Task.isCancelled, self.session.track?.identity == track.identity else { return }
            if isSmall, let larger {
                self.session.cover = larger
                self.logger.info("Using a \(larger.sharp?.width ?? 0, privacy: .public)-pixel cover from the iTunes catalog")
            }
            guard self.settings.motionCovers, let address = match.page, let film = await MotionCover.film(for: address),
                  !Task.isCancelled, self.session.track?.identity == track.identity else { return }
            self.session.film = film
        }
    }

    // MARK: - Overlay

    /// Between two songs, a poster that's up stays up: its page carries over to the next one.
    private var holdsPage: Bool {
        let isUp = overlay.visibility.desktop || overlay.visibility.lockScreen
        return isUp && session.isChangingSong && session.shownPage?.isPoster == true
    }

    /// A song without words to show has its cover up instead. A page that's up may show the last song's until this one's
    /// is ready; otherwise it waits for its own.
    private var showsCover: Bool {
        guard settings.wordlessCovers, session.isWordless, session.cover != nil else { return false }
        return overlay.visibility.desktop || overlay.visibility.lockScreen || coverIdentity == session.track?.identity
    }

    /// Lyrics, or a page or cover in their place.
    var hasSomethingToShow: Bool { session.hasSyncedLyrics || holdsPage || showsCover }

    private func refreshOverlay() {
        overlay.apply(OverlayController.Conditions(
            hasLyrics: hasSomethingToShow,
            isPlaying: session.isPlaying,
            session: screenSession.reasons,
            showOnDesktop: settings.showOnDesktop,
            showOnLockScreen: settings.showOnLockScreen,
            lockScreenAvailable: overlay.lockSpace.isAvailable,
            previewingLockScreen: overlay.isPreviewingLockScreen
        ))
        let onLockScreen = overlay.visibility.lockScreen && screenSession.reasons.contains(.screenLocked)
        screenAwake.setHeld(onLockScreen && settings.keepAwakeWhenLocked)
        // Nothing on screen: no need to listen, or to know to the second where the song is.
        let isShowing = overlay.visibility.desktop || overlay.visibility.lockScreen
        tracker.setPrecise(isShowing)
        reactor.setWanted(settings.reactToMusic && session.track != nil, isShowing: isShowing)
    }
}
