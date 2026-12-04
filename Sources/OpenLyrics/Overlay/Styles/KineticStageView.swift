import SwiftUI

/// The moving word styles, shared by the Mac and the iPad.
enum KineticStyle: String, CaseIterable, Identifiable, Sendable {
    case stack, lens, globe, constellation, wave, spotlight, imessage

    var id: String { rawValue }
    var title: String { self == .imessage ? "iMessage" : rawValue.capitalized }

    /// Base word size, relative to the Text Size setting.
    var sizeFactor: CGFloat {
        switch self {
        case .lens, .globe: 2.2
        case .wave: 1.6
        case .stack, .spotlight: 2.2
        case .constellation: 2.5
        // For iMessage, the message text size.
        case .imessage: 0.78
        }
    }

    /// Height of the style's area, in multiples of the base size.
    var height: CGFloat {
        switch self {
        case .stack: 3.8
        case .lens, .globe: 5.6
        case .constellation: 5
        case .wave: 4.6
        case .spotlight: 3.6
        case .imessage: 15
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

    /// Words a constellation takes before a new one begins, at the next line. Sane range: 10–25.
    static let chapterWords = 14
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
            if groups.isEmpty || count + line.words.count > chapterWords {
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
    var icons: Bool
    var colors: LyricColors
    var baseSize: CGFloat
    var beat: Beat

    var body: some View {
        let bridge = style == .constellation || style == .imessage ? nil : events.first { $0.kind == .constellation }
        let stars = bridge.flatMap { script.bridges[$0.start] }
        let takeover = stars == nil ? 0 : (bridge?.envelope(at: time ?? 0) ?? 0)
        let handoff = ConstellationLayout.handoff(takeover)
        ZStack {
            if let time, let lyrics, handoff.words > 0 {
                words(of: lyrics, at: time).opacity(handoff.words)
            }
            if let stars, let time, handoff.stars > 0 {
                constellation(stars, at: time).opacity(handoff.stars)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: baseSize * style.height)
        // iMessage's base size is its text size; its effects are drawn at a word style's scale.
        .modifier(SceneLayers(events: events, time: time ?? 0, baseSize: style == .imessage ? baseSize * 2.8 : baseSize, colors: colors))
    }

    @ViewBuilder
    private func words(of lyrics: Lyrics, at time: TimeInterval) -> some View {
        switch style {
        case .stack:
            chips(StackLayout.words(in: lyrics, at: time, icons: icons), time: time)
        case .spotlight:
            chips(SpotlightLayout.words(in: script.entries, starts: script.starts, at: time, icons: icons), time: time)
        case .lens:
            warped(LensLayout.words(in: script.entries, starts: script.starts, at: time, icons: icons), LensConfig.warp)
        case .globe:
            warped(GlobeLayout.words(on: script.page, starts: script.starts, at: time), GlobeConfig.warp)
        case .wave:
            warped(WaveLayout.words(in: lyrics, at: time), WaveConfig.warp(at: time))
        case .imessage:
            ChatView(chat: script.chat, time: time, colors: colors, size: baseSize, beat: beat)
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
