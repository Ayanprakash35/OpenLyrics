import AppKit

/// Everything the overlay shows, in one observable place: the track, its lyrics, where playback is,
/// and the colors. The coordinator writes it; the SwiftUI views only read it.
@MainActor
final class LyricsSession: ObservableObject {
    enum LookupState: Equatable {
        /// No track.
        case idle
        /// Waiting for the track's length, then asking the providers.
        case searching
        case found(Lyrics.Kind, source: String)
        case notFound
        /// No provider could be reached.
        case unavailable
    }

    @Published private(set) var track: NowPlayingMonitor.Track?
    @Published var isPlaying = false
    @Published var clock: PlaybackClock?
    @Published private(set) var lyrics: Lyrics?
    @Published private(set) var lookupState: LookupState = .idle
    @Published var palette: ArtworkPalette = .fallback
    /// The artwork's distinct colors, leading first (see `ColorExtractor.Result.accents`).
    @Published var accents: [PaletteColor] = []
    /// The cover itself, for the menu.
    @Published var artwork: NSImage?
    /// The cover made ready to fill the screen, for the Cascade poster.
    @Published var cover: PosterCover?
    /// The album's moving cover, saved on disk, when it has one.
    @Published var film: URL?
    /// What the moving styles need, built once per lyrics.
    private(set) var styleScript = StyleScript.empty
    /// All sung words in order, and which of them begin a line, for the beat bounce.
    private(set) var allWords: [LyricWord] = []
    private(set) var lineStartFlags: [Bool] = []
    /// Each line's verse, for Mix's "every verse".
    private(set) var verses: [Int] = []
    /// The song's effects and easter eggs.
    private(set) var sceneScript = SceneScript.empty

    /// Synced lyrics, a running clock and playback: there is something to follow along with.
    var hasSyncedLyrics: Bool { lyrics?.isSynced == true }

    /// The lookup is over and there are no words to follow: the track has no vocals, or its lyrics
    /// weren't found, aren't timed or can't be reached.
    var isWordless: Bool {
        switch lookupState {
        case .idle, .searching: false
        case .found: !hasSyncedLyrics
        case .notFound, .unavailable: true
        }
    }

    /// The page last on screen, so it holds while a new song's lyrics are on their way. Not
    /// published: the overlay writes it as it draws.
    var shownPage: LyricsPage?

    /// Between songs: the new one plays, and its lyrics are being looked up.
    var isChangingSong: Bool { track != nil && lookupState == .searching }

    /// Starts over for a new track (or none).
    func begin(_ track: NowPlayingMonitor.Track?) {
        if track?.identity != self.track?.identity {
            artwork = nil
            // The old cover stays until the new one is ready, so one melts into the other.
            if track == nil {
                cover = nil
                film = nil
            }
        }
        self.track = track
        clock = nil
        setLyrics(nil)
        lookupState = track == nil ? .idle : .searching
    }

    func setLookup(_ lookup: LyricsLookup) {
        switch lookup {
        case .found(let found):
            setLyrics(found)
            lookupState = .found(found.kind, source: found.source)
        case .notFound:
            setLyrics(nil)
            lookupState = .notFound
        case .unavailable:
            setLyrics(nil)
            lookupState = .unavailable
        }
    }

    private func setLyrics(_ new: Lyrics?) {
        lyrics = new
        sceneScript = new.map { SceneDirector.script(for: $0, track: .init(title: track?.title ?? "", artist: track?.artist ?? "")) } ?? .empty
        styleScript = new.map { StyleScript(lyrics: $0, scenes: sceneScript) } ?? .empty
        verses = new.map(StyleMix.verses(of:)) ?? []
        allWords = styleScript.entries.map(\.word)
        lineStartFlags = styleScript.entries.map { $0.index == 0 }
    }

    /// The artwork colors to build lyric colors from: the full accent list once known, else the
    /// two the palette keeps; none without artwork, for the standard colors.
    var artworkAccents: [PaletteColor] {
        guard accents.isEmpty else { return accents }
        return palette == .fallback ? [] : [palette.primary, palette.secondary]
    }

    func setSearching() {
        lookupState = .searching
    }

    /// The playback position at monotonic `time`, shifted by `offset`; nil without a clock.
    func position(at time: TimeInterval, offset: TimeInterval) -> TimeInterval? {
        clock.map { $0.position(at: time) + offset }
    }
}

extension NowPlayingMonitor.Track {
    /// Identifies the track across notifications and queries; falls back to its title and artist
    /// when the player gives no ID.
    var identity: String {
        "\(player.rawValue)|" + (id.isEmpty ? "\(title)|\(artist)" : id)
    }
}
