import ActivityKit
import Foundation

/// The lock-screen card: one Live Activity that lasts across songs, updated with each line.
/// Shared by the app (which starts and updates it) and the widget extension (which draws it).
struct LyricsActivityAttributes: ActivityAttributes {
    /// One word of the current line, with its color and icon already chosen by the app.
    struct Word: Codable, Hashable {
        var text: String
        /// sRGB hex of the word's color.
        var color: String
        /// An SF Symbol name or an emoji shown after the word, or nil.
        var icon: String?
        var iconIsEmoji = false
        var spaceAfter = true
    }

    /// How the card's background looks.
    enum Background: String, Codable, Hashable, CaseIterable {
        /// Nothing behind the words: they float over the wallpaper.
        case clear
        /// The system's own frosted card.
        case glass
        /// A dark wash of the album's color.
        case tinted
    }

    struct ContentState: Codable, Hashable {
        enum Phase: String, Codable, Hashable {
            /// Showing a line.
            case lyrics
            /// Between lines (an instrumental part).
            case instrumental
            /// Music is playing but there are no synced lyrics for it.
            case noLyrics
            /// Looking the song up.
            case searching
            /// Nothing playing.
            case waiting
        }

        var phase: Phase
        var title: String
        var artist: String
        var words: [Word] = []
        /// The word being sung, when the card highlights word by word.
        var sungIndex: Int?
        var next: String = ""
        /// When the line started and ends, for the bar that fills by itself as it's sung.
        var lineStart: Date = .distantPast
        var lineEnd: Date = .distantPast
        var isPlaying = false
        var background: Background = .clear
        /// sRGB hex of the album's leading color, for the bar and the tinted background.
        var accent: String = "FFFFFF"
        /// sRGB hex of the sung word's box and the text inside it.
        var box: String = "FFFFFF"
        var boxText: String = "1A1A1F"
    }
}

extension LyricsActivityAttributes.ContentState {
    static func waiting(background: LyricsActivityAttributes.Background) -> Self {
        Self(phase: .waiting, title: "", artist: "", background: background)
    }
}
