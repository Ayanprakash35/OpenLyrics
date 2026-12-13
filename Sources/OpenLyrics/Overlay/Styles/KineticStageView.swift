import SwiftUI

/// The moving word styles, shared by the Mac and the iPad.
enum KineticStyle: String, CaseIterable, Identifiable, Sendable {
    case stack, lens, visual, fisheyeVisual
    case codestyle, codestyleVisual, branches, web, constellation
    case imessage, money, map, notifications
    case globe, wave, spotlight
    case cascade, cascadeNight, marker, ticker, billboard

    enum Category: String, CaseIterable, Sendable {
        case kinetic = "Kinetic"
        case scenes = "Scenes"
        case screens = "Screens"
        case posters = "Posters"

        var summary: String {
            switch self {
            case .kinetic: "Words that move."
            case .scenes: "Words that draw."
            case .screens: "Words on a phone."
            case .posters: "Words on a whole page."
            }
        }

        var symbol: String {
            switch self {
            case .kinetic: "textformat.size"
            case .scenes: "scribble.variable"
            case .screens: "iphone"
            case .posters: "rectangle.inset.filled"
            }
        }
    }

    /// Whether a style shows word icons: always, never, or as Show Icons says.
    enum Icons: Sendable { case always, never, setting }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stack: "Stack"
        case .lens: "Fisheye"
        case .visual: "Icon Stack"
        case .fisheyeVisual: "Fisheye Icons"
        case .codestyle: "Code"
        case .codestyleVisual: "Code Icons"
        case .imessage: "Messages"
        case .money: "Wallet"
        case .map: "Map Walk"
        case .notifications: "Notifications"
        case .cascadeNight: "Cascade Night"
        default: rawValue.capitalized
        }
    }

    var summary: String {
        switch self {
        case .stack: "Each sung word drops onto a tilted pile that sways in 3D."
        case .lens: "Three words under a magnifier: the sung one swells, its neighbours curl away."
        case .visual: "A straight stack of words, each with its own little picture."
        case .fisheyeVisual: "The magnifier, with pictures beside the words."
        case .codestyle: "Lines typed into an editor, syntax colours and all, with a red caret."
        case .codestyleVisual: "The editor, with pictures dropped in beside the words."
        case .branches: "A path grows across the screen, lighting a dot for every word."
        case .web: "Each line strings itself into a web, one thread per word."
        case .constellation: "Each line becomes a little star map, word by word."
        case .imessage: "A chat thread: their lines type in grey, yours send in blue."
        case .money: "Every line a payment, with a balance that rises and falls."
        case .map: "A stroll through San Francisco, dropping a pin for each line."
        case .notifications: "Lines pile up as alerts from different apps, with a widget now and then."
        case .globe: "The whole song wrapped round a ball that turns to the sung word."
        case .wave: "The line rides a slow ripple."
        case .spotlight: "One giant word at a time."
        case .cascade: "The album cover fills the screen. Words come out of the distance and fly past you."
        case .cascadeNight: "White and mint on black: each word drops away and the next grows down out of a little stair."
        case .marker: "A page of prose with the line set in bold, swept by a highlighter as it's sung."
        case .ticker: "The sung words in a yellow box, the song racing past in a blur around them."
        case .billboard: "Huge slanted words piling up a phrase at a time, the newest in pink."
        }
    }

    var category: Category {
        switch self {
        case .stack, .lens, .visual, .fisheyeVisual, .globe, .wave, .spotlight: .kinetic
        case .codestyle, .codestyleVisual, .branches, .web, .constellation: .scenes
        case .imessage, .money, .map, .notifications: .screens
        case .cascade, .cascadeNight, .marker, .ticker, .billboard: .posters
        }
    }

    var icons: Icons {
        switch self {
        case .visual, .fisheyeVisual, .codestyleVisual: .always
        case .stack, .spotlight, .cascade: .setting
        default: .never
        }
    }

    /// The phone-screen styles keep Apple's own colors and typeface; the posters their own.
    var ownsLook: Bool { category == .screens || category == .posters }

    /// Base word size, relative to the Text Size setting.
    var sizeFactor: CGFloat {
        switch self {
        case .stack, .spotlight, .visual: 2.2
        case .lens, .fisheyeVisual: 2.6
        case .globe: 2.2
        case .wave: 1.6
        case .constellation: 2.5
        case .branches, .web: 2.1
        case .codestyle, .codestyleVisual: 0.72
        // For the phone screens, the message text size.
        case .imessage, .money, .map, .notifications: 0.78
        // For the posters, a sixteenth of the card's width.
        case .cascade, .cascadeNight, .marker, .ticker, .billboard: 1.6
        }
    }

    /// Height of the style's area, in multiples of the base size.
    var height: CGFloat {
        switch self {
        case .stack, .visual: 3.8
        case .lens, .fisheyeVisual: 4.4
        case .globe: 5.6
        case .constellation: 5
        case .branches: 5.5
        case .web: 5.8
        case .wave: 4.6
        case .spotlight: 3.6
        case .codestyle, .codestyleVisual: 8
        case .imessage, .money, .notifications: 15
        case .map: 17
        case .cascade, .cascadeNight, .marker, .ticker, .billboard: PosterConfig.widthInBase * PosterConfig.aspect + 0.4
        }
    }
}

/// What the styles need from a song, worked out once when its lyrics arrive.
struct StyleScript: Sendable {
    /// A few lines drawn as one constellation.
    struct Chapter: Sendable {
        var event: SceneEvent
        var nodes: [ConstellationNode]
    }

    var entries: [LensLayout.Entry] = []
    var starts: [TimeInterval] = []
    var page: [PageWord] = []
    /// The whole song in constellations, for the Constellation style.
    var chapters: [Chapter] = []
    /// The constellations that bridges set off in the other styles, by start time.
    var bridges: [TimeInterval: [ConstellationNode]] = [:]
    /// The song as a conversation, for the iMessage style.
    var chat = ChatScript.empty
    /// The posters' plans.
    var marker = MarkerScript.empty
    var ticker = TickerScript.empty
    var billboard = BillboardScript.empty

    static let empty = StyleScript()
    /// Tells one song's words from the next's, so the old ones can fade as the new ones come.
    let id = UUID()

    /// Fewest words a constellation takes; shorter lines join the next. Sane range: 1–8.
    static let chapterWords = 4
    /// Seconds a constellation stays when the next is a while off.
    static let chapterTail: TimeInterval = 2

    private init() {}

    init(lyrics: Lyrics, scenes: SceneScript) {
        entries = LensLayout.entries(in: lyrics)
        starts = entries.map(\.word.start)
        page = PageLayout.page(lyrics, maxWidth: GlobeConfig.maxWidth, rowHeight: GlobeConfig.rowHeight, lineGap: GlobeConfig.lineGap)
        for event in scenes.events where event.kind == .constellation {
            bridges[event.start] = ConstellationLayout.nodes(for: event, in: lyrics)
        }
        chapters = Self.chapters(of: lyrics)
        chat = ChatScript(lyrics: lyrics)
        marker = MarkerScript(entries: entries)
        ticker = TickerScript(entries: entries)
        billboard = BillboardScript(lyrics: lyrics)
    }

    private static func chapters(of lyrics: Lyrics) -> [Chapter] {
        var groups: [[LyricLine]] = []
        var count = 0
        for line in lyrics.lines where !line.isGap {
            if groups.isEmpty || count >= chapterWords {
                groups.append([])
                count = 0
            }
            groups[groups.count - 1].append(line)
            count += line.words.count
        }
        return groups.enumerated().compactMap { number, lines in
            guard let first = lines.first?.words.first, let last = lines.last else { return nil }
            let next = number + 1 < groups.count ? groups[number + 1].first?.words.first?.start ?? .infinity : .infinity
            let event = SceneEvent(kind: .constellation, start: first.start, end: min(next - 0.02, last.end + chapterTail),
                                   seed: UInt64(number &+ 1) &* 0x9E37_79B9)
            return Chapter(event: event, nodes: ConstellationLayout.nodes(for: event, in: lyrics))
        }
    }

    func chapter(at time: TimeInterval) -> Chapter? {
        chapters.last { $0.event.start <= time }.flatMap { time <= $0.event.end ? $0 : nil }
    }
}

/// The words of a moving style at one moment, with the effects around them. A bridge's constellation
/// takes over while it lasts (in the Constellation style the whole song already is one).
struct KineticStageView: View {
    var style: KineticStyle
    var lyrics: Lyrics?
    var script: StyleScript
    var events: [SceneEvent]
    var time: TimeInterval?
    /// Show Icons, for the styles that leave icons to the setting.
    var icons: Bool
    var colors: LyricColors
    var baseSize: CGFloat
    var beat: Beat
    /// For the posters: the screen to fill. Nil draws them as a card sized from the base size.
    var posterSize: CGSize? = nil
    /// Scales the words of a poster whose page always fills `posterSize` (Cascade).
    var posterZoom: CGFloat = 1
    /// The album cover, for the poster that stands on it.
    var cover: PosterCover? = nil
    /// The cover's moving version, when it has one (Mac only).
    var film: URL? = nil
    /// Draws a poster's page without words while there are no lyrics, between two songs.
    var holdsPage = false
    /// Seconds the page has been moving; nil goes by the song's time.
    var pageTime: TimeInterval? = nil
    /// Cascade's cover as it is, with nothing drawn on it.
    var isCoverOnly = false

    private var posterWidth: CGFloat { posterSize?.width ?? baseSize * PosterConfig.widthInBase }

    var body: some View {
        let bridge = style.category != .kinetic ? nil : events.first { $0.kind == .constellation }
        let stars = bridge.flatMap { script.bridges[$0.start] }
        // A slow hand-over each way, the stars zooming past as they go.
        let takeover = stars == nil ? 0 : (bridge?.envelope(at: time ?? 0, ramp: 1) ?? 0)
        let handoff = ConstellationLayout.handoff(takeover)
        let held = holdsPage && style.category == .posters
        let lyrics = self.lyrics ?? (held ? Lyrics.nothing : nil)
        let shownTime = time ?? (held ? 0 : nil)
        ZStack {
            if let time = shownTime, let lyrics, handoff.words > 0 {
                if style.category == .posters, style != .cascade, posterSize != nil {
                    // A filling poster's bare page lies under its words, which fade from song to song.
                    barePage
                    ZStack {
                        if !lyrics.lines.isEmpty { words(of: lyrics, at: time).id(script.id).transition(.opacity) }
                    }
                    .animation(.easeInOut(duration: PosterConfig.wordsFade), value: script.id)
                } else {
                    words(of: lyrics, at: time).opacity(handoff.words)
                }
            }
            if let stars, let time, handoff.stars > 0 {
                constellation(stars, at: time)
                    .scaleEffect(1 + 0.35 * (1 - handoff.stars))
                    .blur(radius: baseSize * 0.15 * (1 - handoff.stars))
                    .opacity(handoff.stars)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: posterSize?.height ?? baseSize * style.height)
        // iMessage's base size is its text size; its effects are drawn at a word style's scale.
        .modifier(SceneLayers(events: events, time: time ?? 0, baseSize: style == .imessage ? baseSize * 2.8 : baseSize, colors: colors))
    }

    private var barePage: some View {
        var bare = self
        bare.script = .empty
        return bare.words(of: .nothing, at: 0)
    }

    @ViewBuilder
    private func words(of lyrics: Lyrics, at time: TimeInterval) -> some View {
        let icons = style.icons == .always || (style.icons == .setting && self.icons)
        switch style {
        case .stack:
            chips(StackLayout.words(in: lyrics, at: time, icons: icons), time: time)
        case .visual:
            chips(StackLayout.words(in: lyrics, at: time, icons: true).map { word in
                var word = word
                word.x = 0
                word.y *= 1.3
                word.tiltX = 0
                word.tiltY = 0
                word.tiltZ = 0
                return word
            }, time: time)
        case .spotlight:
            chips(SpotlightLayout.words(in: script.entries, starts: script.starts, at: time, icons: icons), time: time)
        case .lens, .fisheyeVisual:
            warped(LensLayout.words(in: script.entries, starts: script.starts, at: time, icons: icons), LensConfig.warp)
        case .codestyle, .codestyleVisual:
            CodeView(lyrics: lyrics, time: time, size: baseSize, icons: icons)
        case .branches:
            BranchesView(lyrics: lyrics, time: time, colors: colors, baseSize: baseSize, beat: beat)
                .frame(width: baseSize * 16, height: baseSize * style.height)
        case .web:
            WebView(lyrics: lyrics, time: time, colors: colors, baseSize: baseSize, beat: beat)
                .frame(width: baseSize * 16, height: baseSize * style.height)
        case .globe:
            warped(GlobeLayout.words(on: script.page, starts: script.starts, at: time), GlobeConfig.warp)
        case .wave:
            warped(WaveLayout.words(in: lyrics, at: time), WaveConfig.warp(at: time))
        case .imessage:
            ChatView(chat: script.chat, time: time, colors: colors, size: baseSize, beat: beat)
        case .money:
            MoneyView(chat: script.chat, time: time, size: baseSize)
        case .map:
            MapStyleView(chat: script.chat, time: time, size: baseSize)
        case .notifications:
            NotificationsView(chat: script.chat, time: time, size: baseSize)
        case .cascade:
            CoverCascadeView(song: script.id, entries: script.entries, starts: script.starts, time: time, cover: cover, film: film, pageTime: pageTime, isCoverOnly: isCoverOnly, colors: colors, icons: icons,
                             beat: beat, width: posterWidth, height: posterSize?.height, zoom: posterZoom)
        case .cascadeNight:
            CascadeView(entries: script.entries, starts: script.starts, time: time, width: posterWidth, height: posterSize?.height)
        case .marker:
            MarkerView(script: script.marker, time: time, width: posterWidth, height: posterSize?.height)
        case .ticker:
            TickerView(script: script.ticker, time: time, width: posterWidth, height: posterSize?.height)
        case .billboard:
            BillboardView(script: script.billboard, time: time, width: posterWidth, height: posterSize?.height)
        case .constellation:
            if let chapter = script.chapter(at: time) {
                // Quick at the start, so a constellation's first word isn't missed.
                let fade = min(Motion.clamp((time - chapter.event.start) / 0.12), Motion.clamp((chapter.event.end - time) / 0.3))
                constellation(chapter.nodes, at: time).opacity(fade)
            }
        }
    }

    private func chips(_ words: [PlacedWord], time: TimeInterval) -> some View {
        KineticWordsView(words: words, colors: colors, baseSize: baseSize, time: time, beat: beat, drift: style == .stack)
    }

    private func warped(_ words: [PlacedWord], _ warp: Warp) -> some View {
        WarpedWordsView(words: words, warp: warp, colors: colors, baseSize: baseSize, beat: beat)
            .frame(width: baseSize * 16, height: baseSize * (style.height + 1))
    }

    private func constellation(_ nodes: [ConstellationNode], at time: TimeInterval) -> some View {
        ConstellationView(frame: ConstellationLayout.frame(nodes: nodes, at: time), colors: colors, baseSize: baseSize, time: time, beat: beat)
            .frame(width: baseSize * 16, height: baseSize * 6)
    }
}
