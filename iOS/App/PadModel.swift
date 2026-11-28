import SwiftUI
import UIKit
import os

/// Everything the iPad app shows, and the work behind it: follows Music, finds the lyrics and the
/// cover's colors, and keeps the lock-screen card in step with the song.
@MainActor
final class PadModel: ObservableObject {
    enum Status: Equatable {
        /// Waiting for permission to see what Music plays.
        case needsAccess
        case denied
        /// Nothing playing.
        case waiting
        case searching
        case found
        case notFound
        /// No lyrics source could be reached.
        case unavailable
    }

    typealias Track = MusicFollower.Track

    /// Minutes of silence after which the card goes away and the app stops running in the
    /// background. Sane range: 5–60.
    static let idleMinutes: TimeInterval = 15

    @Published private(set) var status: Status = .waiting
    @Published private(set) var track: Track?
    @Published private(set) var lyrics: Lyrics?
    @Published private(set) var clock: PlaybackClock?
    @Published private(set) var accents: [PaletteColor] = []
    @Published private(set) var artwork: UIImage?
    @Published private(set) var isDemo = false

    private(set) var lensEntries: [LensLayout.Entry] = []
    private(set) var lensStarts: [TimeInterval] = []
    private(set) var allWords: [LyricWord] = []
    private(set) var lineStartFlags: [Bool] = []
    private(set) var sceneScript = SceneScript.empty
    private(set) var constellations: [TimeInterval: [ConstellationNode]] = [:]

    let settings: PadSettings
    private let logger = Logger(subsystem: "com.openlyrics.ios", category: "Model")
    private let follower = MusicFollower()
    private let service = LyricsService()
    private let card = LyricsActivityController()
    private let keepAlive = KeepAlive()
    private var lookup: Task<Void, Never>?
    private var cardTimer: Timer?
    private var lastCardKey: String?
    private var silentSince: Date?
    private var demoTimer: Timer?

    init(settings: PadSettings) {
        self.settings = settings
    }

    var isPlaying: Bool { clock?.isPlaying == true }
    var hasSyncedLyrics: Bool { lyrics?.isSynced == true }
    var colors: LyricColors { settings.colors(accents: accents) }

    /// The song position now, with the timing adjustment.
    func position(at uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> TimeInterval? {
        clock.map { $0.position(at: uptime) + settings.syncOffset }
    }

    // MARK: - Starting

    func start() async {
        follower.onTrack = { [weak self] track in self?.trackChanged(track) }
        follower.onSample = { [weak self] sample in self?.sampled(sample) }
        let access = await follower.requestAccess()
        if access == .granted { follower.start() }
        // The demo may have started while the permission question was up; leave it running.
        if !isDemo {
            switch access {
            case .granted: break
            case .denied: status = .denied
            case .undetermined: status = .needsAccess
            }
        }
        updateCard()
    }

    func requestAccess() async {
        if await follower.requestAccess() == .granted {
            status = .waiting
            follower.start()
        } else {
            status = .denied
        }
    }

    /// The app came on screen: the only time the lock-screen card can be started.
    func becameActive() {
        follower.poll()
        refreshCard()
        UIApplication.shared.isIdleTimerDisabled = settings.keepScreenOn
    }

    /// Starts or ends the card after a settings change.
    func refreshCard() {
        if settings.lockScreenCard {
            card.start(with: cardState())
            if card.isRunning { keepAlive.start() }
        } else {
            card.end()
            keepAlive.stop()
        }
        lastCardKey = nil
        updateCard()
    }

    var cardIsAllowed: Bool { card.isAllowed }

    // MARK: - The demo

    /// Plays lyrics written for the demo, looping, until real music starts.
    func startDemo() {
        lookup?.cancel()
        isDemo = true
        track = Track(id: "demo", title: "Word by Word", artist: "OpenLyrics Demo", album: "", duration: 26)
        accents = DemoContent.accents
        artwork = nil
        setLyrics(DemoContent.sceneLyrics)
        status = .found
        restartDemoClock()
        demoTimer?.invalidate()
        demoTimer = Timer.scheduledTimer(withTimeInterval: 26, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.restartDemoClock()
                self?.updateCard()
            }
        }
        updateCard()
    }

    func stopDemo() {
        guard isDemo else { return }
        isDemo = false
        demoTimer?.invalidate()
        demoTimer = nil
        track = nil
        clock = nil
        setLyrics(nil)
        status = .waiting
        follower.poll()
        updateCard()
    }

    private func restartDemoClock() {
        clock = PlaybackClock(
            sample: .init(state: .playing, trackID: "demo", position: 0, duration: 26),
            at: ProcessInfo.processInfo.systemUptime
        )
    }

    // MARK: - Following Music

    private func trackChanged(_ new: MusicFollower.Track?) {
        guard !isDemo || new != nil else { return }
        if isDemo {
            isDemo = false
            demoTimer?.invalidate()
            demoTimer = nil
        }
        lookup?.cancel()
        clock = nil
        setLyrics(nil)
        artwork = nil
        accents = []
        guard let new else {
            track = nil
            status = follower.access == .granted ? .waiting : status
            updateCard()
            return
        }
        track = new
        status = .searching
        updateCard()
        let query = TrackQuery(title: new.title, artist: new.artist, album: new.album, duration: new.duration)
        let artworkData = follower.artworkData()
        lookup = Task { [weak self, service] in
            async let found = service.lookup(query, using: Set(LyricsProviderID.allCases))
            async let cover = Self.cover(from: artworkData, for: new)
            let (result, colors) = await (found, cover)
            guard let self, !Task.isCancelled, self.track?.id == new.id else { return }
            self.artwork = colors.image
            self.accents = colors.accents
            switch result {
            case .found(let lyrics):
                self.setLyrics(lyrics)
                self.status = lyrics.isSynced ? .found : .notFound
            case .notFound:
                self.status = .notFound
            case .unavailable:
                self.status = .unavailable
            }
            self.logger.info("Lyrics: \(String(describing: self.status), privacy: .public), \(colors.accents.count, privacy: .public) colors")
            self.updateCard()
        }
    }

    private func sampled(_ sample: NowPlayingMonitor.PositionSample) {
        guard !isDemo, sample.trackID == track?.id else { return }
        let now = sample.measuredAt
        if var running = clock, running.trackID == sample.trackID {
            running.apply(sample, at: now)
            if running != clock { clock = running }
        } else {
            clock = PlaybackClock(sample: sample, at: now)
        }
        silentSince = isPlaying ? nil : (silentSince ?? Date())
        if let since = silentSince, Date().timeIntervalSince(since) > Self.idleMinutes * 60, card.isRunning {
            logger.info("Nothing playing for a while; ending the card")
            card.end()
            keepAlive.stop()
        }
        updateCard()
    }

    /// The cover and its colors: Music's own artwork, else the iTunes catalog's.
    private nonisolated static func cover(from data: Data?, for track: MusicFollower.Track) async -> (image: UIImage?, accents: [PaletteColor]) {
        var cover = data
        if cover == nil, !track.artist.isEmpty {
            cover = await ArtworkLookup.artwork(artist: track.artist, album: track.album, title: track.title)
        }
        guard let cover else { return (nil, []) }
        return (UIImage(data: cover), ColorExtractor.extract(fromImageData: cover)?.accents ?? [])
    }

    private func setLyrics(_ new: Lyrics?) {
        lyrics = new
        lensEntries = new.map(LensLayout.entries(in:)) ?? []
        lensStarts = lensEntries.map(\.word.start)
        allWords = lensEntries.map(\.word)
        lineStartFlags = lensEntries.map { $0.index == 0 }
        let script = new.map {
            SceneDirector.script(for: $0, track: .init(title: track?.title ?? "", artist: track?.artist ?? ""))
        } ?? .empty
        sceneScript = script
        constellations = [:]
        if let new {
            for event in script.events where event.kind == .constellation {
                constellations[event.start] = ConstellationLayout.nodes(for: event, in: new)
            }
        }
    }

    // MARK: - The lock-screen card

    /// Sends the card the current line when something it shows has changed, and sets a timer for
    /// the next change (the next line, or the next word when the card follows words).
    func updateCard() {
        cardTimer?.invalidate()
        cardTimer = nil
        guard card.isRunning else { return }
        let (state, key, next) = cardContent()
        if key != lastCardKey {
            lastCardKey = key
            card.update(state, staleAfter: state.phase == .lyrics ? state.lineEnd.addingTimeInterval(60) : nil)
        }
        if let next, next > 0 {
            cardTimer = Timer.scheduledTimer(withTimeInterval: next, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateCard() }
            }
        }
    }

    private func cardState() -> LyricsActivityAttributes.ContentState { cardContent().state }

    /// What the card shows now, for the preview in Settings; a sample line when nothing plays.
    var cardPreview: LyricsActivityAttributes.ContentState {
        let state = cardContent().state
        guard state.phase != .lyrics else { return state }
        let colors = settings.colors(accents: accents.isEmpty ? DemoContent.accents : accents)
        let sample = ["Every", "word", "lights", "up", "the", "moment"]
        return .init(
            phase: .lyrics, title: "Word by Word", artist: "OpenLyrics Demo",
            words: sample.enumerated().map { index, text in
                let icon = settings.showIcons ? WordIcons.icon(for: text) : nil
                return .init(text: text, color: colors.resolved(slot: index).lyric.hex, icon: icon?.symbol, iconIsEmoji: icon?.isEmoji ?? false)
            },
            sungIndex: settings.cardWordByWord ? 2 : nil, next: "Colors borrowed from the cover",
            lineStart: .now, lineEnd: .now.addingTimeInterval(4), isPlaying: true, background: settings.cardBackground,
            accent: colors.resolved(slot: 0).highlight.hex, box: colors.resolved(slot: 2).highlight.hex, boxText: colors.boxedText.hex
        )
    }

    /// The card's contents now, a key that changes only when they do, and seconds until they next
    /// change while playing.
    private func cardContent() -> (state: LyricsActivityAttributes.ContentState, key: String, next: TimeInterval?) {
        let background = settings.cardBackground
        guard let track else {
            return (.waiting(background: background), "waiting|\(background)", nil)
        }
        let colors = self.colors
        var state = LyricsActivityAttributes.ContentState(
            phase: .searching, title: track.title, artist: track.artist, background: background,
            accent: colors.resolved(slot: 0).highlight.hex, box: colors.highlight.hex, boxText: colors.boxedText.hex
        )
        let base = "\(track.id)|\(background)|\(state.accent)"
        switch status {
        case .searching: return (state, "\(base)|searching", nil)
        case .found: break
        default:
            state.phase = .noLyrics
            return (state, "\(base)|none", nil)
        }
        guard let lyrics, let time = position() else { return (state, "\(base)|searching", nil) }
        state.isPlaying = isPlaying
        let now = Date()
        func date(_ songTime: TimeInterval) -> Date { now.addingTimeInterval(songTime - time) }
        let lines = lyrics.lines
        let index = lyrics.lineIndex(at: time)
        let upcoming = lines[(index.map { $0 + 1 } ?? 0)...].first { !$0.isGap }
        state.next = upcoming?.text ?? ""

        guard let index, !lines[index].isGap else {
            // Before the first line, or an instrumental part.
            state.phase = .instrumental
            let start = index.map { lines[$0].start } ?? 0
            let end = upcoming?.start ?? (index.map { lines[$0].end } ?? start)
            state.lineStart = date(start)
            state.lineEnd = date(end)
            let next = isPlaying ? max(0.05, end - time) : nil
            return (state, "\(base)|gap\(index ?? -1)|\(isPlaying)", next)
        }
        let line = lines[index]
        state.phase = .lyrics
        state.lineStart = date(line.start)
        state.lineEnd = date(line.end)
        state.words = line.words.enumerated().map { position, word in
            let slot = position + Int(line.start.rounded())
            let icon = settings.showIcons ? WordIcons.icon(for: word.text) : nil
            return .init(text: word.text, color: colors.resolved(slot: slot).lyric.hex,
                         icon: icon?.symbol, iconIsEmoji: icon?.isEmoji ?? false, spaceAfter: word.spaceAfter)
        }
        var next = line.end - time
        if settings.cardWordByWord, let sung = line.words.lastIndex(where: { $0.start <= time }) {
            state.sungIndex = sung
            state.box = colors.resolved(slot: sung + Int(line.start.rounded())).highlight.hex
            if sung + 1 < line.words.count { next = line.words[sung + 1].start - time }
        } else if settings.cardWordByWord, let first = line.words.first {
            next = first.start - time
        }
        return (state, "\(base)|line\(index)|word\(state.sungIndex ?? -1)|\(isPlaying)", isPlaying ? max(0.05, next) : nil)
    }
}
