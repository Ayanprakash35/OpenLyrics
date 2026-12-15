import AppKit
import Combine

/// The user's choices, stored in UserDefaults. SwiftUI views observe it directly; the app reacts to
/// changes through `objectWillChange`.
@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()

    enum Position: String, CaseIterable, Sendable {
        case top, center, bottom

        var title: String {
            switch self {
            case .top: "Top"
            case .center: "Center"
            case .bottom: "Bottom"
            }
        }
    }

    enum TextSize: String, CaseIterable, Sendable {
        case small, medium, large, huge

        var title: String {
            switch self {
            case .small: "Small"
            case .medium: "Medium"
            case .large: "Large"
            case .huge: "Huge"
            }
        }

        /// Point size of the current line on the desktop; the lock screen scales it up.
        var pointSize: CGFloat {
            switch self {
            case .small: 26
            case .medium: 34
            case .large: 44
            case .huge: 56
            }
        }
    }

    enum Style: String, CaseIterable, Codable, Sendable {
        case stack, lens, visual, fisheyeVisual
        case codestyle, codestyleVisual, branches, web, constellation
        case imessage, money, map, notifications
        case globe, wave, spotlight
        case cascade, cascadeNight, marker, ticker, billboard
        /// One line at a time, filling word by word.
        case lines

        /// Its group in the window: Lines sits with the kinetic styles.
        var category: KineticStyle.Category { kinetic?.category ?? .kinetic }

        /// The moving style this is; nil for Lines.
        var kinetic: KineticStyle? { KineticStyle(rawValue: rawValue) }

        var title: String { kinetic?.title ?? rawValue.capitalized }
    }

    /// How the colors spread over the words.
    enum ColorStyle: String, CaseIterable, Sendable {
        /// Each word's box, text and icon in the next of the cover's colors.
        case perWord
        /// Every word blends the same gradients.
        case gradient

        var title: String {
            switch self {
            case .perWord: "Each Word Its Own Color"
            case .gradient: "Blend Colors Within Words"
            }
        }
    }

    /// Which lyric color a custom color replaces.
    enum ColorRole: String, CaseIterable, Sendable {
        case lyric, highlight, secondary

        var title: String {
            switch self {
            case .lyric: "Lyric Text"
            case .highlight: "Highlight"
            case .secondary: "Secondary Text"
            }
        }
    }

    /// Steps the timing menu items nudge the offset by, in seconds.
    static let offsetStep: TimeInterval = 0.1
    static let offsetRange: ClosedRange<TimeInterval> = -5...5

    private let defaults: UserDefaults

    @Published var showOnDesktop: Bool { didSet { defaults.set(showOnDesktop, forKey: Key.showOnDesktop) } }
    @Published var showOnLockScreen: Bool { didSet { defaults.set(showOnLockScreen, forKey: Key.showOnLockScreen) } }
    @Published var position: Position { didSet { defaults.set(position.rawValue, forKey: Key.position) } }
    @Published var textSize: TextSize { didSet { defaults.set(textSize.rawValue, forKey: Key.textSize) } }
    @Published var style: Style { didSet { defaults.set(style.rawValue, forKey: Key.style) } }
    @Published var showIcons: Bool { didSet { defaults.set(showIcons, forKey: Key.showIcons) } }
    /// Rain, cars, flags, the bridge constellation and the songs' easter eggs.
    @Published var funEffects: Bool { didSet { defaults.set(funEffects, forKey: Key.funEffects) } }
    /// The typeface of the word styles (the phone-screen styles keep Apple's).
    @Published var font: LyricFont {
        didSet {
            defaults.set(font.rawValue, forKey: Key.font)
            LyricFont.current = font
        }
    }
    /// Scales the lyrics on top of Text Size, from the window's Size slider.
    @Published var sizeScale: Double { didSet { defaults.set(sizeScale, forKey: Key.sizeScale) } }
    /// How often Mix moves on to the next style.
    enum MixInterval: String, CaseIterable, Codable, Sendable {
        case line, twoLines, fourLines, verse, song

        var title: String {
            switch self {
            case .line: "Every line"
            case .twoLines: "Every 2 lines"
            case .fourLines: "Every 4 lines"
            case .verse: "Every verse"
            case .song: "Every song"
            }
        }
    }

    /// One saved mix: its own styles, pace and order.
    struct Mix: Codable, Identifiable, Equatable, Sendable {
        var id = UUID()
        var name: String
        var styles: [Style]
        var every: MixInterval
        /// A different order for each song, instead of the list's.
        var shuffle: Bool
    }

    /// Mix: switch between several styles as the song goes, using the chosen mix.
    @Published var mixEnabled: Bool { didSet { defaults.set(mixEnabled, forKey: Key.mixEnabled) } }
    /// Every saved mix; there's always at least one.
    @Published var mixes: [Mix] {
        didSet {
            if mixes.isEmpty { mixes = [Self.starterMix] }
            if !mixes.contains(where: { $0.id == activeMixID }) { activeMixID = mixes[0].id }
            defaults.set(try? JSONEncoder().encode(mixes), forKey: Key.mixes)
        }
    }
    /// The mix that plays when Mix is on.
    @Published var activeMixID: UUID { didSet { defaults.set(activeMixID.uuidString, forKey: Key.activeMix) } }

    var activeMix: Mix {
        get { mixes.first { $0.id == activeMixID } ?? mixes[0] }
        set {
            guard let index = mixes.firstIndex(where: { $0.id == newValue.id }) else { return }
            mixes[index] = newValue
        }
    }

    /// The chosen mix's styles, pace and order.
    var mixStyles: [Style] {
        get { activeMix.styles }
        set { activeMix.styles = newValue }
    }
    var mixEvery: MixInterval {
        get { activeMix.every }
        set { activeMix.every = newValue }
    }
    var mixShuffle: Bool {
        get { activeMix.shuffle }
        set { activeMix.shuffle = newValue }
    }

    /// Adds an empty mix, chooses it and returns it.
    @discardableResult
    func addMix() -> Mix {
        var number = mixes.count + 1
        while mixes.contains(where: { $0.name == "Mix \(number)" }) { number += 1 }
        let mix = Mix(name: "Mix \(number)", styles: [], every: .twoLines, shuffle: false)
        mixes.append(mix)
        activeMixID = mix.id
        return mix
    }

    func removeMix(_ id: UUID) {
        mixes.removeAll { $0.id == id }
    }

    private static let starterMix = Mix(name: "Mix 1", styles: [.stack, .lens, .codestyle, .imessage], every: .twoLines, shuffle: false)

    /// Each style's own size, on top of Text Size and Scale; 1 when it hasn't been changed.
    @Published var styleScales: [String: Double] { didSet { defaults.set(styleScales, forKey: Key.styleScales) } }

    func scale(for style: Style) -> Double { styleScales[style.rawValue] ?? 1 }

    func setScale(_ scale: Double, for style: Style) {
        styleScales[style.rawValue] = abs(scale - 1) < 0.005 ? nil : scale
    }
    /// The styles listed in the menu bar menu.
    @Published var pinnedStyles: [Style] { didSet { defaults.set(pinnedStyles.map(\.rawValue), forKey: Key.pinnedStyles) } }
    /// Half the frame rate: a little less smooth, a good deal less CPU.
    @Published var saveEnergy: Bool { didSet { defaults.set(saveEnergy, forKey: Key.saveEnergy) } }
    /// Words and icons bump gently with each sung word.
    @Published var beatBounce: Bool { didSet { defaults.set(beatBounce, forKey: Key.beatBounce) } }
    /// The track's title and artist above the lyrics on the lock screen.
    @Published var showTrackName: Bool { didSet { defaults.set(showTrackName, forKey: Key.showTrackName) } }
    /// Cascade plays the album's moving cover when it has one.
    @Published var motionCovers: Bool { didSet { defaults.set(motionCovers, forKey: Key.motionCovers) } }
    /// An instrumental, or a song whose lyrics can't be found, shows its album cover with no words
    /// on it; off shows nothing.
    @Published var wordlessCovers: Bool { didSet { defaults.set(wordlessCovers, forKey: Key.wordlessCovers) } }
    /// The lock screen's clock, date and name drawn back over a poster that fills the screen.
    @Published var posterChrome: Bool { didSet { defaults.set(posterChrome, forKey: Key.posterChrome) } }
    /// Colors from the album artwork; off uses `customColors`.
    @Published var autoColors: Bool { didSet { defaults.set(autoColors, forKey: Key.autoColors) } }
    @Published var colorStyle: ColorStyle { didSet { defaults.set(colorStyle.rawValue, forKey: Key.colorStyle) } }
    @Published var customColors: LyricColors {
        didSet {
            defaults.set(customColors.lyric.hex, forKey: Key.lyricColor)
            defaults.set(customColors.highlight.hex, forKey: Key.highlightColor)
            defaults.set(customColors.secondary.hex, forKey: Key.secondaryColor)
        }
    }
    /// The display lyrics show on; 0 follows the main display (the one with the menu bar).
    @Published var displayID: UInt32 { didSet { defaults.set(Int(displayID), forKey: Key.displayID) } }
    /// The chosen display's lasting identity, so it's found again when reconnected under another number.
    var displayUUID: String? { didSet { defaults.set(displayUUID, forKey: Key.displayUUID) } }
    /// While unlocked, posters fill the chosen display when it's a second one, such as a Sidecar iPad.
    @Published var posterFillsDisplay: Bool { didSet { defaults.set(posterFillsDisplay, forKey: Key.posterFillsDisplay) } }
    /// Move with the beat of the Mac's sound output (needs Screen & System Audio Recording access).
    @Published var reactToMusic: Bool { didSet { defaults.set(reactToMusic, forKey: Key.reactToMusic) } }
    @Published var showNextLine: Bool { didSet { defaults.set(showNextLine, forKey: Key.showNextLine) } }
    @Published var keepAwakeWhenLocked: Bool { didSet { defaults.set(keepAwakeWhenLocked, forKey: Key.keepAwakeWhenLocked) } }
    /// Seconds added to the playback position before choosing what to show: positive shows lyrics
    /// sooner, for lyrics that lag the music.
    @Published var syncOffset: TimeInterval { didSet { defaults.set(syncOffset, forKey: Key.syncOffset) } }
    /// Waits for the output device's delay (Bluetooth headphones, AirPlay), so the words land with
    /// the sound you hear rather than the sound the player sends.
    @Published var matchOutputDelay: Bool { didSet { defaults.set(matchOutputDelay, forKey: Key.matchOutputDelay) } }
    /// Each song's own nudge, by track identity, on top of the overall offset.
    @Published var songOffsets: [String: Double] { didSet { defaults.set(songOffsets, forKey: Key.songOffsets) } }

    func songOffset(for track: String?) -> TimeInterval { track.flatMap { songOffsets[$0] } ?? 0 }

    func nudgeSongOffset(by delta: TimeInterval, for track: String) {
        let nudged = ((songOffset(for: track) + delta) / Self.offsetStep).rounded() * Self.offsetStep
        let clamped = min(max(nudged, Self.offsetRange.lowerBound), Self.offsetRange.upperBound)
        songOffsets[track] = abs(clamped) < 0.001 ? nil : clamped
    }
    @Published var players: Set<NowPlayingMonitor.Player> {
        didSet { defaults.set(players.map(\.rawValue).sorted(), forKey: Key.players) }
    }
    @Published var providers: Set<LyricsProviderID> {
        didSet { defaults.set(providers.map(\.rawValue).sorted(), forKey: Key.providers) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.showOnDesktop: true,
            Key.showOnLockScreen: true,
            Key.showNextLine: true,
            // A Mac never sleeps while its display is kept on, so only for those who ask for it.
            Key.keepAwakeWhenLocked: false,
            Key.showIcons: true,
            Key.funEffects: true,
            Key.beatBounce: true,
            Key.autoColors: true,
        ])
        showOnDesktop = defaults.bool(forKey: Key.showOnDesktop)
        showOnLockScreen = defaults.bool(forKey: Key.showOnLockScreen)
        position = defaults.string(forKey: Key.position).flatMap(Position.init) ?? .bottom
        textSize = defaults.string(forKey: Key.textSize).flatMap(TextSize.init) ?? .medium
        style = defaults.string(forKey: Key.style).flatMap(Style.init) ?? .stack
        showIcons = defaults.bool(forKey: Key.showIcons)
        funEffects = defaults.bool(forKey: Key.funEffects)
        saveEnergy = defaults.bool(forKey: Key.saveEnergy)
        font = defaults.string(forKey: Key.font).flatMap(LyricFont.init) ?? .sfPro
        sizeScale = defaults.object(forKey: Key.sizeScale) as? Double ?? 1
        mixEnabled = defaults.bool(forKey: Key.mixEnabled)
        let loaded: [Mix]
        if let data = defaults.data(forKey: Key.mixes), let saved = try? JSONDecoder().decode([Mix].self, from: data), !saved.isEmpty {
            loaded = saved
        } else {
            // From before there could be several: the one mix becomes the first.
            loaded = [Mix(name: "Mix 1",
                          styles: (defaults.stringArray(forKey: Key.mixStyles) ?? ["stack", "lens", "codestyle", "imessage"]).compactMap(Style.init),
                          every: defaults.string(forKey: Key.mixEvery).flatMap(MixInterval.init) ?? .twoLines,
                          shuffle: defaults.bool(forKey: Key.mixShuffle))]
        }
        mixes = loaded
        let savedID = defaults.string(forKey: Key.activeMix).flatMap(UUID.init)
        activeMixID = savedID.flatMap { id in loaded.contains { $0.id == id } ? id : nil } ?? loaded[0].id
        var scales = defaults.dictionary(forKey: Key.styleScales) as? [String: Double] ?? [:]
        // Posters now fill the screen at size 1; sizes set to blow up the old card would only crop it.
        if !defaults.bool(forKey: Key.postersFill) {
            for style in [Style.cascade, .cascadeNight, .marker, .ticker, .billboard] { scales[style.rawValue] = nil }
            defaults.set(scales, forKey: Key.styleScales)
            defaults.set(true, forKey: Key.postersFill)
        }
        styleScales = scales
        pinnedStyles = (defaults.stringArray(forKey: Key.pinnedStyles) ?? ["stack", "lens", "imessage"]).compactMap(Style.init)
        beatBounce = defaults.bool(forKey: Key.beatBounce)
        showTrackName = defaults.bool(forKey: Key.showTrackName)
        wordlessCovers = defaults.object(forKey: Key.wordlessCovers) as? Bool ?? true
        motionCovers = defaults.object(forKey: Key.motionCovers) as? Bool ?? true
        posterChrome = defaults.object(forKey: Key.posterChrome) as? Bool ?? true
        autoColors = defaults.bool(forKey: Key.autoColors)
        colorStyle = defaults.string(forKey: Key.colorStyle).flatMap(ColorStyle.init) ?? .perWord
        let standard = LyricColors.standard
        customColors = LyricColors(
            lyric: defaults.string(forKey: Key.lyricColor).flatMap(PaletteColor.init(hex:)) ?? standard.lyric,
            highlight: defaults.string(forKey: Key.highlightColor).flatMap(PaletteColor.init(hex:)) ?? standard.highlight,
            secondary: defaults.string(forKey: Key.secondaryColor).flatMap(PaletteColor.init(hex:)) ?? standard.secondary
        )
        displayID = UInt32(clamping: defaults.integer(forKey: Key.displayID))
        displayUUID = defaults.string(forKey: Key.displayUUID)
        posterFillsDisplay = defaults.object(forKey: Key.posterFillsDisplay) as? Bool ?? true
        reactToMusic = defaults.bool(forKey: Key.reactToMusic)
        showNextLine = defaults.bool(forKey: Key.showNextLine)
        keepAwakeWhenLocked = defaults.bool(forKey: Key.keepAwakeWhenLocked)
        syncOffset = min(max(defaults.double(forKey: Key.syncOffset), Self.offsetRange.lowerBound), Self.offsetRange.upperBound)
        matchOutputDelay = defaults.object(forKey: Key.matchOutputDelay) as? Bool ?? true
        songOffsets = defaults.dictionary(forKey: Key.songOffsets) as? [String: Double] ?? [:]
        let storedPlayers = (defaults.stringArray(forKey: Key.players) ?? []).compactMap(NowPlayingMonitor.Player.init)
        players = defaults.object(forKey: Key.players) == nil ? Set(NowPlayingMonitor.Player.allCases) : Set(storedPlayers)
        let storedProviders = (defaults.stringArray(forKey: Key.providers) ?? []).compactMap(LyricsProviderID.init)
        var chosen = defaults.object(forKey: Key.providers) == nil ? Set(LyricsProviderID.allCases) : Set(storedProviders)
        // Kugou arrived later: switch it on once for anyone who'd already picked their sources.
        if !defaults.bool(forKey: Key.kugouAdded) {
            chosen.insert(.kugou)
            defaults.set(chosen.map(\.rawValue).sorted(), forKey: Key.providers)
            defaults.set(true, forKey: Key.kugouAdded)
        }
        providers = chosen
        LyricFont.current = font
    }

    /// The colors to draw with: from the album when `autoColors`, else the custom ones.
    func lyricColors(accents: [PaletteColor]) -> LyricColors {
        var colors = autoColors ? LyricColors.fromArtwork(accents: accents) : customColors
        colors.perWord = colorStyle == .perWord
        return colors
    }

    /// Picking a color turns Auto Sync off and keeps the other two colors as they look now.
    func setCustomColor(_ color: PaletteColor, for role: ColorRole, current: LyricColors) {
        customColors = LyricColors(
            lyric: role == .lyric ? color : current.lyric,
            highlight: role == .highlight ? color : current.highlight,
            secondary: role == .secondary ? color : current.secondary
        )
        autoColors = false
    }

    func resetColors() {
        customColors = .standard
        autoColors = true
    }

    func nudgeOffset(by delta: TimeInterval) {
        let nudged = ((syncOffset + delta) / Self.offsetStep).rounded() * Self.offsetStep
        syncOffset = min(max(nudged, Self.offsetRange.lowerBound), Self.offsetRange.upperBound)
    }

    /// The space-level override for troubleshooting the lock-screen overlay (`defaults write
    /// com.openlyrics.app lockScreenSpaceLevel -int 500`); nil to use the built-in level.
    var lockScreenSpaceLevel: Int32? {
        defaults.object(forKey: Key.lockScreenSpaceLevel) == nil ? nil : Int32(defaults.integer(forKey: Key.lockScreenSpaceLevel))
    }

    private enum Key {
        static let showOnDesktop = "showOnDesktop"
        static let showOnLockScreen = "showOnLockScreen"
        static let position = "position"
        static let textSize = "textSize"
        static let style = "style"
        static let showIcons = "showIcons"
        static let funEffects = "funEffects"
        static let saveEnergy = "saveEnergy"
        static let font = "font"
        static let sizeScale = "sizeScale"
        static let pinnedStyles = "pinnedStyles"
        static let mixEnabled = "mixEnabled"
        static let mixStyles = "mixStyles"
        static let mixEvery = "mixEvery"
        static let mixShuffle = "mixShuffle"
        static let mixes = "mixes"
        static let activeMix = "activeMix"
        static let styleScales = "styleScales"
        static let postersFill = "postersFill"
        static let beatBounce = "beatBounce"
        static let showTrackName = "showTrackName"
        static let posterChrome = "posterChrome"
        static let wordlessCovers = "instrumentalCovers"
        static let motionCovers = "motionCovers"
        static let autoColors = "autoColors"
        static let colorStyle = "colorStyle"
        static let lyricColor = "lyricColor"
        static let highlightColor = "highlightColor"
        static let secondaryColor = "secondaryColor"
        static let displayID = "displayID"
        static let displayUUID = "displayUUID"
        static let posterFillsDisplay = "posterFillsDisplay"
        static let reactToMusic = "reactToMusic"
        static let showNextLine = "showNextLine"
        static let keepAwakeWhenLocked = "keepAwakeWhenLocked"
        static let syncOffset = "syncOffset"
        static let matchOutputDelay = "matchOutputDelay"
        static let songOffsets = "songOffsets"
        static let kugouAdded = "kugouAdded"
        static let players = "players"
        static let providers = "providers"
        static let lockScreenSpaceLevel = "lockScreenSpaceLevel"
    }
}
