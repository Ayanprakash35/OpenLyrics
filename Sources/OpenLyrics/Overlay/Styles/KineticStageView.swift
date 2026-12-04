import SwiftUI

/// The moving word styles, shared by the Mac and the iPad.
enum KineticStyle: String, CaseIterable, Identifiable, Sendable {
    case stack, lens, visual, fisheyeVisual
    case codestyle, codestyleVisual, branches, web, constellation
    case imessage, money, map, notifications
    case globe, wave, spotlight

    enum Category: String, CaseIterable, Sendable {
        case kinetic = "Kinetic type"
        case scenes = "Motion scenes"
        case native = "Native Design"
        case more = "More styles"

        var summary: String {
            switch self {
            case .kinetic: "The words themselves move."
            case .scenes: "The words draw a picture as they go."
            case .native: "The song as screens on a phone."
            case .more: "OpenLyrics' own."
            }
        }
    }

    /// Whether a style shows word icons: always, never, or as Show Icons says.
    enum Icons: Sendable { case always, never, setting }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stack: "Ship"
        case .lens: "Fisheye"
        case .visual: "Visual"
        case .fisheyeVisual: "Fisheye Visual"
        case .codestyle: "Codestyle"
        case .codestyleVisual: "Codestyle Visual"
        case .imessage: "Native Design"
        case .money: "Native Design Money"
        case .map: "Native Design Map"
        case .notifications: "Native Design Notifications"
        default: rawValue.capitalized
        }
    }

    var summary: String {
        switch self {
        case .stack: "Words land one by one on a wall that drifts in 3D."
        case .lens: "A tight stack of three words, bulging through a lens."
        case .visual: "A centred stack, with an icon for every word that has one."
        case .fisheyeVisual: "Fisheye, with icons beside the words that have one."
        case .codestyle: "The lyric typed out as code, under a blinking red cursor."
        case .codestyleVisual: "Codestyle, with icons beside the words that have one."
        case .branches: "A line draws itself, and each word lights a node on it."
        case .web: "Each line spun into a spider's web, a strand for every word."
        case .constellation: "Each line traced as a constellation, star by star."
        case .imessage: "The song as a message thread, a bubble for every line."
        case .money: "The song as a run of payments, one for every line."
        case .map: "A walk across San Francisco, with a pin for every line."
        case .notifications: "Lines arrive as lock-screen notifications, stacks and widgets."
        case .globe: "The whole song printed on a ball that turns to the sung word."
        case .wave: "The line on a rippling ribbon."
        case .spotlight: "One huge word at a time."
        }
    }

    var category: Category {
        switch self {
        case .stack, .lens, .visual, .fisheyeVisual: .kinetic
        case .codestyle, .codestyleVisual, .branches, .web, .constellation: .scenes
        case .imessage, .money, .map, .notifications: .native
        case .globe, .wave, .spotlight: .more
        }
    }

    var icons: Icons {
        switch self {
        case .visual, .fisheyeVisual, .codestyleVisual: .always
        case .stack, .spotlight: .setting
        default: .never
        }
    }

    /// The phone-screen styles keep Apple's own colors and typeface.
    var ownsLook: Bool { category == .native }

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

    static let empty = StyleScript()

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

    var body: some View {
        let bridge = style.category != .kinetic && style.category != .more ? nil : events.first { $0.kind == .constellation }
        let stars = bridge.flatMap { script.bridges[$0.start] }
        // A slow hand-over each way, the stars zooming past as they go.
        let takeover = stars == nil ? 0 : (bridge?.envelope(at: time ?? 0, ramp: 1) ?? 0)
        let handoff = ConstellationLayout.handoff(takeover)
        ZStack {
            if let time, let lyrics, handoff.words > 0 {
                words(of: lyrics, at: time).opacity(handoff.words)
            }
            if let stars, let time, handoff.stars > 0 {
                constellation(stars, at: time)
                    .scaleEffect(1 + 0.35 * (1 - handoff.stars))
                    .blur(radius: baseSize * 0.15 * (1 - handoff.stars))
                    .opacity(handoff.stars)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: baseSize * style.height)
        // iMessage's base size is its text size; its effects are drawn at a word style's scale.
        .modifier(SceneLayers(events: events, time: time ?? 0, baseSize: style == .imessage ? baseSize * 2.8 : baseSize, colors: colors))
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
