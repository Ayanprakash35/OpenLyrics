import Foundation

/// What the overlay shows at a moment: a style, or only the album cover.
struct LyricsPage: Equatable {
    typealias Style = Settings.Style

    var style: Style
    /// The cover without any words, for a track that has none to sing.
    var isCoverOnly = false

    static let cover = LyricsPage(style: .cascade, isCoverOnly: true)

    var isPoster: Bool { style.kinetic?.category == .posters }
}

/// Remembers the last page drawn, so one page fades into the next when the kind of page changes,
/// such as from a song in another style to an instrumental's cover.
@MainActor
final class PageTurn {
    /// A page not drawn for this long is gone: what comes next starts afresh. Sane range: 0.2–1.
    static let memory: TimeInterval = 0.5

    private var page: LyricsPage?
    private var from: LyricsPage?
    private var turnedAt: TimeInterval = 0
    private var drawnAt: TimeInterval = -.infinity

    /// The page being left and how long ago, as `next` is drawn at monotonic `now`.
    func turn(to next: LyricsPage, at now: TimeInterval) -> (from: LyricsPage?, since: TimeInterval) {
        if next != page {
            // Cascade with words and without is one page that changes by itself; fading between two
            // copies of it would start a moving cover over.
            from = now - drawnAt < Self.memory && page?.style != next.style ? page : nil
            turnedAt = now
            page = next
        }
        drawnAt = now
        return (from, now - turnedAt)
    }
}
