import Foundation

/// The iPad app's settings, kept in UserDefaults.
@MainActor
final class PadSettings: ObservableObject {
    enum Style: String, CaseIterable, Identifiable {
        case stack, lens
        var id: String { rawValue }
        var title: String {
            switch self {
            case .stack: "Stack"
            case .lens: "Lens"
            }
        }
    }

    enum TextSize: String, CaseIterable, Identifiable {
        case small, medium, large, huge
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        var scale: CGFloat {
            switch self {
            case .small: 0.8
            case .medium: 1
            case .large: 1.25
            case .huge: 1.55
            }
        }
    }

    typealias CardBackground = LyricsActivityAttributes.Background

    @Published var style: Style { didSet { save(style.rawValue, Key.style) } }
    @Published var textSize: TextSize { didSet { save(textSize.rawValue, Key.textSize) } }
    /// Each word its own album color, or blended gradients.
    @Published var perWordColors: Bool { didSet { save(perWordColors, Key.perWordColors) } }
    @Published var showIcons: Bool { didSet { save(showIcons, Key.showIcons) } }
    @Published var effects: Bool { didSet { save(effects, Key.effects) } }
    @Published var beatBounce: Bool { didSet { save(beatBounce, Key.beatBounce) } }
    /// The lyrics card on the lock screen.
    @Published var lockScreenCard: Bool { didSet { save(lockScreenCard, Key.lockScreenCard) } }
    @Published var cardBackground: CardBackground { didSet { save(cardBackground.rawValue, Key.cardBackground) } }
    /// Box each word on the card as it's sung (an update per word, which iPadOS may slow down).
    @Published var cardWordByWord: Bool { didSet { save(cardWordByWord, Key.cardWordByWord) } }
    @Published var keepScreenOn: Bool { didSet { save(keepScreenOn, Key.keepScreenOn) } }
    /// Seconds added to the playback position: positive shows lyrics sooner.
    @Published var syncOffset: Double { didSet { save(syncOffset, Key.syncOffset) } }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.perWordColors: true, Key.showIcons: true, Key.effects: true, Key.beatBounce: true,
            Key.lockScreenCard: true, Key.keepScreenOn: true,
        ])
        style = defaults.string(forKey: Key.style).flatMap(Style.init) ?? .stack
        textSize = defaults.string(forKey: Key.textSize).flatMap(TextSize.init) ?? .medium
        perWordColors = defaults.bool(forKey: Key.perWordColors)
        showIcons = defaults.bool(forKey: Key.showIcons)
        effects = defaults.bool(forKey: Key.effects)
        beatBounce = defaults.bool(forKey: Key.beatBounce)
        lockScreenCard = defaults.bool(forKey: Key.lockScreenCard)
        cardBackground = defaults.string(forKey: Key.cardBackground).flatMap(CardBackground.init) ?? .clear
        cardWordByWord = defaults.bool(forKey: Key.cardWordByWord)
        keepScreenOn = defaults.bool(forKey: Key.keepScreenOn)
        syncOffset = defaults.double(forKey: Key.syncOffset)
    }

    func colors(accents: [PaletteColor]) -> LyricColors {
        var colors = LyricColors.fromArtwork(accents: accents)
        colors.perWord = perWordColors
        return colors
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
    }

    private enum Key {
        static let style = "style"
        static let textSize = "textSize"
        static let perWordColors = "perWordColors"
        static let showIcons = "showIcons"
        static let effects = "effects"
        static let beatBounce = "beatBounce"
        static let lockScreenCard = "lockScreenCard"
        static let cardBackground = "cardBackground"
        static let cardWordByWord = "cardWordByWord"
        static let keepScreenOn = "keepScreenOn"
        static let syncOffset = "syncOffset"
    }
}
