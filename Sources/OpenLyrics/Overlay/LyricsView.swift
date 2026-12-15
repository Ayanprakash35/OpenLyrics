import SwiftUI

/// Where an overlay draws.
enum OverlaySurface: Sendable {
    case desktop, lockScreen
}

/// How the lyrics look, resolved from the settings and the surface.
struct LyricsStyle: Equatable {
    var fontSize: CGFloat
    var highlight: Color
    var glow: Color
    var showNextLine: Bool
    var backdrop: Bool
    var surface: OverlaySurface

    var font: Font { .system(size: fontSize, weight: .bold, design: .rounded) }
    var nextFont: Font { .system(size: fontSize * 0.55, weight: .semibold, design: .rounded) }
    var wordSpacing: CGFloat { fontSize * 0.26 }
    var unsung: Color { .white.opacity(0.38) }
    /// Widest the current line may run before wrapping.
    var maxLineWidth: CGFloat { fontSize * 22 }
}

/// The overlay's root view: picks the line for the current playback position every frame.
struct LyricsOverlayView: View {
    @ObservedObject var session: LyricsSession
    @ObservedObject var settings: Settings
    let surface: OverlaySurface
    /// The screen's menu bar and Dock, so the desktop overlay sits clear of them.
    var screenInsets = EdgeInsets()
    /// The overlay is on an extra display, such as a Sidecar iPad.
    var onSecondDisplay = false

    /// The latest music analysis, when music reactions run; read every frame.
    var audio: (() -> AudioAnalysisState)?
    /// False while the window is hidden: nothing is drawn and the frame timeline stops, so a
    /// hidden overlay costs nothing.
    var isVisible = true

    var body: some View {
        if isVisible {
            frames
        } else {
            // Nothing to draw, but still the window's full size.
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @State private var pace = FramePace()
    @State private var pageClock = PageClock()
    @State private var pageTurn = PageTurn()
    @State private var glowLook = PosterGlowLook.fromOpenGlow()

    /// Sooner by the overall and this song's offsets; later by the time the sound takes to reach you.
    private var offset: TimeInterval {
        settings.syncOffset + settings.songOffset(for: session.track?.identity)
            - (settings.matchOutputDelay ? OutputDelay.shared.seconds : 0)
    }

    private var frames: some View {
        // 60 fps around word changes, 20 otherwise; half that with Save Energy (see FramePace). One
        // still frame while paused. Always the same timeline, so the page lives on between songs.
        let isRunning = session.isPlaying && (session.hasSyncedLyrics || holds(page(for: mix(at: nil))))
        return TimelineView(PacedSchedule(pace: pace, isRunning: isRunning)) { _ in
            frame(at: session.hasSyncedLyrics ? session.position(at: ProcessInfo.processInfo.systemUptime, offset: offset) : nil)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        .padding(padding)
    }

    /// A poster's page stays up without words: while the next song's lyrics are looked up, while the
    /// overlay fades out if there are none, and when only the cover shows.
    private func holds(_ page: LyricsPage) -> Bool {
        page.isCoverOnly || (page.isPoster && !(session.hasSyncedLyrics && session.clock != nil))
    }

    /// The page to show for Mix's pick or the chosen style.
    private func page(for pick: StyleMix.Pick) -> LyricsPage {
        if session.isWordless, settings.wordlessCovers, session.cover != nil, showsCovers { return .cover }
        // Between songs, what was up stays up where the next page isn't known yet.
        if !session.hasSyncedLyrics, let shown = session.shownPage, shown.isCoverOnly || (settings.mixEnabled && session.isChangingSong) { return shown }
        return LyricsPage(style: pick.current)
    }

    /// A cover without words fills a screen of its own. Over your windows it only takes the place
    /// of a poster's card: the other styles have no page there to put it on.
    private var showsCovers: Bool {
        postersFill || (settings.mixEnabled ? settings.mixStyles : [settings.style]).contains { $0.kinetic?.category == .posters }
    }

    /// The style on screen now: the chosen one, or Mix's pick and the one it's taking over from.
    private func mix(at time: TimeInterval?) -> StyleMix.Pick {
        guard settings.mixEnabled, settings.mixStyles.count > 1,
              let pick = StyleMix.pick(settings.mixStyles, every: settings.mixEvery, shuffle: settings.mixShuffle, lyrics: session.lyrics,
                                       verses: session.verses, track: session.track?.identity ?? "", at: time) else {
            return StyleMix.Pick(current: settings.style, previous: nil, since: 100)
        }
        return pick
    }

    private func frame(at time: TimeInterval?) -> some View {
        let pick = mix(at: time)
        let page = page(for: pick)
        let _ = session.shownPage = page
        let turn = pageTurn.turn(to: page, at: ProcessInfo.processInfo.systemUptime)
        // Mix times its changes by the song; any other change of page is timed from when it came.
        let mixes = pick.previous != nil && page == LyricsPage(style: pick.current)
        let previous = mixes ? pick.previous.map { LyricsPage(style: $0) } : turn.from
        let since = mixes ? pick.since : turn.since
        let isChanging = previous != nil && since < StyleMix.crossfade
        let over = isChanging ? Motion.smooth(since, duration: StyleMix.crossfade) : 1
        let _ = updatePace(at: time, style: page.style, changing: isChanging)
        // A change of style: the old one fades as the new one comes up. A full page stays whole
        // under another, or the desktop would show through both.
        return ZStack {
            if isChanging, let previous {
                frame(previous, at: time).opacity(postersFill && previous.isPoster && page.isPoster ? 1 : 1 - over)
            }
            frame(page, at: time).opacity(over)
        }
    }

    @ViewBuilder
    private func frame(_ page: LyricsPage, at time: TimeInterval?) -> some View {
        switch page.style {
        case .lines:
            VStack(spacing: style.fontSize * 0.4) {
                if let caption = shownCaption { TrackCaption(text: caption, size: style.fontSize) }
                LyricsStage(lyrics: session.lyrics, time: time, style: style, caption: nil)
                    .scaleEffect(1 + 0.018 * beat(at: time).pulse)
                    .modifier(SceneLayers(events: scenes(at: time), time: time ?? 0, baseSize: style.fontSize * 1.9, colors: colors))
            }
        default:
            if postersFill, page.isPoster, let kinetic = page.style.kinetic {
                poster(kinetic, page: page, time: time)
            } else {
                kinetic(page, time: time)
            }
        }
    }

    /// Posters cover the whole lock screen, and a second display, which has no windows to keep clear
    /// of unless you say so. On the main display they stay a card.
    private var postersFill: Bool {
        surface == .lockScreen || (onSecondDisplay && settings.posterFillsDisplay)
    }

    /// A poster filling the screen: the whole screen, edge to edge, past the margins the other
    /// styles keep. Scale and the style's own size zoom in from there.
    private func poster(_ kinetic: KineticStyle, page shown: LyricsPage, time: TimeInterval?) -> some View {
        GeometryReader { proxy in
            let zoom = settings.sizeScale * settings.scale(for: shown.style)
            // Cascade's cover always fills the screen; only its words take the size.
            let page = kinetic == .cascade ? 1 : zoom
            ZStack {
                KineticStageView(style: kinetic, lyrics: shown.isCoverOnly ? nil : session.lyrics, script: shown.isCoverOnly ? .empty : session.styleScript,
                                 events: [], time: time,
                                 icons: settings.showIcons, colors: colors, baseSize: kineticSize(kinetic), beat: beat(at: time),
                                 posterSize: CGSize(width: proxy.size.width * page, height: proxy.size.height * page),
                                 posterZoom: zoom / page, cover: session.cover, film: CoverFilm.allowed(settings) ? session.film : nil,
                                 holdsPage: holds(shown), pageTime: pageTime, isCoverOnly: shown.isCoverOnly)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                if kinetic == .cascade {
                    PosterGlow(palette: session.palette, look: glowLook, audio: audio?(), tick: ProcessInfo.processInfo.systemUptime)
                        .opacity(session.cover == nil ? 0 : 1)
                        .animation(.easeInOut(duration: CoverCascadeConfig.coverFade), value: session.cover == nil)
                        .allowsHitTesting(false)
                }
                if settings.posterChrome {
                    let lit = kinetic != .cascade || shown.isCoverOnly ? 1 : 1 - (session.cover?.veil ?? 0)
                    let behindClock = kinetic == .cascade ? session.cover.map { $0.behindClock * lit } : nil
                    let behindName = kinetic == .cascade ? session.cover.map { $0.behindName * lit } : nil
                    let inks = [PosterLockChrome.isPale(behindClock), PosterLockChrome.isPale(behindName)]
                    ZStack {
                        PosterLockChrome(style: kinetic, size: proxy.size, caption: settings.showTrackName ? caption : nil,
                                         showsAccount: surface == .lockScreen, behindClock: behindClock, behindName: behindName)
                            .id(inks).transition(.opacity)
                    }
                    .animation(.easeInOut(duration: CoverCascadeConfig.coverFade), value: inks)
                }
            }
        }
        .padding(EdgeInsets(top: -padding.top, leading: -padding.leading, bottom: -padding.bottom, trailing: -padding.trailing))
    }

    private var pageTime: TimeInterval {
        pageClock.advance(to: ProcessInfo.processInfo.systemUptime, isRunning: session.isPlaying)
    }

    /// The beat to bounce to: from the lyrics' timing when Bounce to the Beat is on, and from the
    /// Mac's sound when React to the Music runs — whichever hits harder.
    private func beat(at time: TimeInterval?) -> Beat {
        var beat = Beat.none
        if settings.beatBounce, let time {
            beat = Beat.fromLyrics(words: session.allWords, lineStarts: session.lineStartFlags, at: time)
        }
        if let audio = audio?(), audio.hasAudio, !audio.isSilent {
            let pulse = Double(audio.beatPulse)
            beat = beat.combined(with: Beat(pulse: pulse, hop: pulse * 0.8))
        }
        return beat
    }

    /// The track name, when it's wanted and there's a lock screen to put it on.
    private var shownCaption: String? {
        surface == .lockScreen && settings.showTrackName ? caption : nil
    }

    /// Tells the schedule when the next burst of motion is due.
    private func updatePace(at time: TimeInterval?, style chosen: Settings.Style, changing: Bool) {
        pace.setSavingEnergy(settings.saveEnergy)
        if changing {
            pace.setFastWindow(from: Date(), until: Date().addingTimeInterval(StyleMix.crossfade))
            return
        }
        guard let time else { return }
        let starts: [TimeInterval]
        switch chosen {
        case .stack:
            guard let lyrics = session.lyrics, let index = lyrics.lineIndex(at: time) else { return }
            // The line's words, plus the next line's start (the stack clears and pops).
            starts = lyrics.lines[index].words.map(\.start) + (index + 1 < lyrics.lines.count ? [lyrics.lines[index + 1].start] : [])
        case .lines:
            starts = session.lyrics?.lines.map(\.start) ?? []
        case .marker:
            // The highlighter sweeps and the page pans the whole time.
            pace.setFastWindow(from: Date().addingTimeInterval(-1), until: Date().addingTimeInterval(1))
            return
        case .imessage:
            // Typing, sending and tapbacks move between the words too.
            starts = (session.styleScript.starts + session.styleScript.chat.events).sorted()
        default:
            starts = session.styleScript.starts
        }
        let now = Date()
        // Vehicles, flags and bursts move across the screen: smooth frames until they're done.
        if let until = scenes(at: time).filter({ SceneView.needsFastFrames($0.kind) }).map(\.end).max() {
            pace.setFastWindow(from: now, until: now.addingTimeInterval(until - time))
            return
        }
        guard let window = FramePace.window(starts: starts, at: time, length: chosen == .cascade ? CoverCascadeConfig.settled : FramePaceConfig.fastWindow,
                                                   lead: chosen == .cascade ? CoverCascadeConfig.lead : 0) else {
            pace.setFastWindow(from: .distantFuture, until: .distantPast)
            return
        }
        pace.setFastWindow(from: now.addingTimeInterval(window.from - time), until: now.addingTimeInterval(window.until - time))
    }

    /// The moving styles, under the track name on the lock screen.
    @ViewBuilder
    private func kinetic(_ page: LyricsPage, time: TimeInterval?) -> some View {
        if let kinetic = page.style.kinetic {
            let base = kineticSize(kinetic)
            VStack(spacing: base * 0.25) {
                if let caption = shownCaption { TrackCaption(text: caption, size: base) }
                KineticStageView(style: kinetic, lyrics: page.isCoverOnly ? nil : session.lyrics, script: page.isCoverOnly ? .empty : session.styleScript,
                                 events: scenes(at: time), time: time, icons: settings.showIcons, colors: colors, baseSize: base, beat: beat(at: time),
                                 cover: session.cover, film: kinetic == .cascade && CoverFilm.allowed(settings) ? session.film : nil,
                                 holdsPage: holds(page), pageTime: page.isPoster ? pageTime : nil, isCoverOnly: page.isCoverOnly)
            }
        }
    }

    /// The effects running at `time`, when they're on.
    private func scenes(at time: TimeInterval?) -> [SceneEvent] {
        guard settings.funEffects, let time else { return [] }
        return session.sceneScript.active(at: time)
    }

    private var colors: LyricColors { settings.lyricColors(accents: session.artworkAccents) }

    /// The moving styles' base word size: bigger than a line of text, since one word
    /// carries the moment.
    private func kineticSize(_ kinetic: KineticStyle) -> CGFloat {
        settings.textSize.pointSize * kinetic.sizeFactor * (surface == .lockScreen ? 1.2 : 1) * settings.sizeScale
            * settings.scale(for: Settings.Style(rawValue: kinetic.rawValue) ?? .lines)
    }

    private var style: LyricsStyle {
        let scale: CGFloat = surface == .lockScreen ? 1.3 : 1
        return LyricsStyle(
            fontSize: settings.textSize.pointSize * scale * settings.sizeScale * settings.scale(for: .lines),
            highlight: colors.highlight.color,
            glow: colors.lyric.color,
            showNextLine: settings.showNextLine,
            backdrop: false,
            surface: surface
        )
    }

    private var caption: String? {
        guard let track = session.track, !track.title.isEmpty else { return nil }
        return track.artist.isEmpty ? track.title : "\(track.title) — \(track.artist)"
    }

    private var alignment: Alignment {
        guard surface == .desktop else { return .center }
        switch settings.position {
        case .top: return .top
        case .center: return .center
        case .bottom: return .bottom
        }
    }

    private var padding: EdgeInsets {
        switch surface {
        case .desktop:
            EdgeInsets(top: screenInsets.top + 28, leading: 40, bottom: screenInsets.bottom + 48, trailing: 40)
        case .lockScreen:
            // A little below center: clear of the clock above and the login field below.
            EdgeInsets(top: 160, leading: 60, bottom: 40, trailing: 60)
        }
    }
}

/// The track name above the lyrics on the lock screen: small, light and see-through, so it doesn't
/// compete with the words.
struct TrackCaption: View {
    var text: String
    /// The lyrics' base size; the caption is a fraction of it, never below legible.
    var size: CGFloat

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: max(10, size * 0.16), weight: .medium))
            .tracking(max(0.6, size * 0.012))
            .foregroundStyle(.white.opacity(0.38))
            .lineLimit(1)
    }
}

/// The current line (karaoke-filled) and, beneath it, the next.
struct LyricsStage: View {
    var lyrics: Lyrics?
    var time: TimeInterval?
    var style: LyricsStyle
    var caption: String?

    var body: some View {
        let index = time.flatMap { lyrics?.lineIndex(at: $0) }
        let current = index.flatMap { lyrics?.lines[$0] }
        let next = nextLine(after: index)

        VStack(spacing: style.fontSize * 0.45) {
            if let caption {
                Text(caption)
                    .font(.system(size: style.fontSize * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 1)
            }
            ZStack {
                if let current, let time {
                    LineView(line: current, time: time, style: style)
                        .id(index)
                        .transition(.asymmetric(
                            insertion: .offset(y: style.fontSize * 0.9).combined(with: .opacity),
                            removal: .offset(y: -style.fontSize * 0.9).combined(with: .opacity)
                        ))
                }
            }
            if style.showNextLine, let next {
                WordFlowLayout(spacing: style.wordSpacing * 0.55, lineSpacing: style.fontSize * 0.08, maxWidth: style.maxLineWidth * 0.9) {
                    ForEach(Array(next.words.enumerated()), id: \.offset) { index, word in
                        Text(word.text)
                            .font(style.nextFont)
                            .foregroundStyle(.white.opacity(0.55))
                            .fixedSize()
                            .layoutValue(key: SpaceAfterKey.self, value: word.spaceAfter)
                            .layoutValue(key: BreakBeforeKey.self, value: LineView.canBreak(before: index, in: next))
                    }
                }
                .shadow(color: .black.opacity(0.45), radius: 4, y: 1)
                .id(next.start)
                .transition(.opacity.combined(with: .offset(y: style.fontSize * 0.4)))
            }
        }
        .padding(.horizontal, style.backdrop ? style.fontSize * 0.75 : 0)
        .padding(.vertical, style.backdrop ? style.fontSize * 0.45 : 0)
        .background {
            if style.backdrop, current != nil || next != nil {
                RoundedRectangle(cornerRadius: style.fontSize * 0.7, style: .continuous)
                    .fill(.black.opacity(0.32))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: style.fontSize * 0.7, style: .continuous))
                    .environment(\.colorScheme, .dark)
                    .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: index)
        .animation(.easeInOut(duration: 0.4), value: style.highlight)
    }

    /// The next line with words after `index` (or the first one, before the lyrics start).
    private func nextLine(after index: Int?) -> LyricLine? {
        guard let lines = lyrics?.lines else { return nil }
        let start = index.map { $0 + 1 } ?? 0
        guard start < lines.count else { return nil }
        return lines[start...].first { !$0.isGap }
    }
}

/// A line of words, each filling as it's sung; or, for a gap, three dots counting down to the next
/// line.
struct LineView: View {
    var line: LyricLine
    var time: TimeInterval
    var style: LyricsStyle

    var body: some View {
        if line.isGap {
            GapDots(progress: line.end > line.start ? (time - line.start) / (line.end - line.start) : 1, style: style)
        } else {
            WordFlowLayout(spacing: style.wordSpacing, lineSpacing: style.fontSize * 0.12, maxWidth: style.maxLineWidth) {
                ForEach(Array(line.words.enumerated()), id: \.offset) { index, word in
                    KaraokeWord(text: word.text, progress: word.progress(at: time), style: style)
                        .layoutValue(key: SpaceAfterKey.self, value: word.spaceAfter)
                        .layoutValue(key: BreakBeforeKey.self, value: Self.canBreak(before: index, in: line))
                }
            }
        }
    }

    static func canBreak(before index: Int, in line: LyricLine) -> Bool {
        guard index > 0 else { return true }
        let previous = line.words[index - 1]
        if previous.spaceAfter { return true }
        let word = line.words[index]
        return word.text.first.map(WordTiming.isSpaceless) == true || previous.text.last.map(WordTiming.isSpaceless) == true
    }
}

/// One word: dim until sung, then filled left to right in the highlight color with a soft edge,
/// lifting slightly and glowing while it's being sung.
struct KaraokeWord: View {
    var text: String
    var progress: Double
    var style: LyricsStyle

    var body: some View {
        let active = progress > 0 && progress < 1
        let lift = style.fontSize * 0.05 * easeOut(progress)
        Text(text)
            .font(style.font)
            .foregroundStyle(style.unsung)
            .overlay {
                Text(text)
                    .font(style.font)
                    .foregroundStyle(style.highlight)
                    .mask { fillMask }
            }
            .shadow(color: .black.opacity(0.45), radius: style.fontSize * 0.12, y: 1)
            .shadow(color: style.glow.opacity(active ? 0.75 : 0), radius: style.fontSize * 0.3)
            .offset(y: -lift)
            .fixedSize()
    }

    /// Opaque up to the fill edge, clear after it, with a soft transition. At 0 nothing shows; at 1
    /// everything does.
    private var fillMask: some View {
        let softness = 0.12
        let edge = -softness + progress * (1 + 2 * softness)
        return LinearGradient(
            stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: min(max(edge - softness, 0), 1)),
                .init(color: .clear, location: min(max(edge + softness, 0), 1)),
                .init(color: .clear, location: 1),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func easeOut(_ t: Double) -> Double {
        let clamped = min(max(t, 0), 1)
        return 1 - (1 - clamped) * (1 - clamped)
    }
}

/// An instrumental break: three dots that light one by one as the next line approaches, breathing
/// gently.
struct GapDots: View {
    var progress: Double
    var style: LyricsStyle

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        let breath = 1 + 0.08 * sin(clamped * .pi * 12)
        HStack(spacing: style.fontSize * 0.32) {
            ForEach(0..<3, id: \.self) { dot in
                let lit = min(max(clamped * 3 - Double(dot), 0), 1)
                Circle()
                    .fill(style.unsung)
                    .overlay(Circle().fill(style.highlight).opacity(lit))
                    .frame(width: style.fontSize * 0.28, height: style.fontSize * 0.28)
                    .scaleEffect(breath)
            }
        }
        .frame(height: style.fontSize * 1.2)
        .shadow(color: .black.opacity(0.4), radius: 4, y: 1)
    }
}
