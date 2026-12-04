import AppKit
import SwiftUI

/// OpenLyrics' window: every style playing on a built-in track, the four settings panels along the
/// top, and a status dot for each player. While it's open, OpenLyrics shows in the Dock.
@MainActor
final class GalleryWindowController: NSWindowController, NSWindowDelegate {
    init(coordinator: LyricsCoordinator) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1120, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = "OpenLyrics"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 900, height: 640)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: GalleryView(coordinator: coordinator, settings: coordinator.settings, session: coordinator.session))
        super.init(window: window)
        window.delegate = self
        window.center()
    }

    required init?(coder: NSCoder) {
        fatalError("GalleryWindowController does not support NSCoder")
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        // Back to a menu-bar app: no Dock icon without the window.
        NSApp.setActivationPolicy(.accessory)
    }
}

/// A style as the window lists it: one of the moving styles, or Lines.
private extension Settings.Style {
    var category: String { kinetic?.category.rawValue ?? KineticStyle.Category.more.rawValue }
    var summary: String { kinetic?.summary ?? "The classic look: a line fills word by word, with the next line underneath." }

    var tile: [Color] {
        switch kinetic?.category {
        case .kinetic: [Color(red: 0.16, green: 0.32, blue: 0.62), Color(red: 0.92, green: 0.55, blue: 0.4)]
        case .scenes: [Color(red: 0.24, green: 0.14, blue: 0.4), Color(red: 0.85, green: 0.3, blue: 0.38)]
        case .native: [Color(red: 0.1, green: 0.4, blue: 0.9), Color(red: 0.4, green: 0.82, blue: 0.95)]
        default: [Color(red: 0.1, green: 0.45, blue: 0.42), Color(red: 0.85, green: 0.78, blue: 0.4)]
        }
    }
}

/// The window's contents.
struct GalleryView: View {
    let coordinator: LyricsCoordinator
    @ObservedObject var settings: Settings
    @ObservedObject var session: LyricsSession
    @State private var previewing: Settings.Style
    @State private var panel: Panel?
    @State private var playerPanel: NowPlayingMonitor.Player?

    enum Panel: String, CaseIterable, Identifiable {
        case size = "Size", font = "Font", lockScreen = "Lock Screen", aesthetics = "Aesthetics"
        var id: String { rawValue }
    }

    init(coordinator: LyricsCoordinator, settings: Settings, session: LyricsSession) {
        self.coordinator = coordinator
        self.settings = settings
        self.session = session
        _previewing = State(initialValue: settings.style)
    }

    private let styles = Settings.Style.allCases

    var body: some View {
        VStack(spacing: 0) {
            stage
            allStyles
        }
        .background(background)
        .environment(\.colorScheme, .dark)
        .frame(minWidth: 900, minHeight: 640)
    }

    private var background: some View {
        LinearGradient(colors: [Color(red: 0.06, green: 0.09, blue: 0.2), Color(red: 0.03, green: 0.03, blue: 0.06)],
                       startPoint: .top, endPoint: .bottom)
            .overlay(RadialGradient(colors: [Color(red: 0.25, green: 0.35, blue: 0.7).opacity(0.35), .clear],
                                    center: .init(x: 0.5, y: 0.35), startRadius: 10, endRadius: 600))
            .ignoresSafeArea()
    }

    // MARK: - The stage

    private var stage: some View {
        ZStack {
            GalleryPreview(style: previewing, settings: settings, accents: session.artworkAccents)
                .padding(.top, 70)
                .padding(.bottom, 150)
                .padding(.horizontal, 90)
            HStack {
                arrow("chevron.left", by: -1)
                Spacer()
                arrow("chevron.right", by: 1)
            }
            .padding(.horizontal, 22)
            VStack {
                topBar
                Spacer()
                details
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 14)
        }
        .frame(maxHeight: .infinity)
    }

    private var topBar: some View {
        HStack {
            Spacer().frame(width: 70)
            Spacer()
            HStack(spacing: 2) {
                ForEach(Panel.allCases) { item in
                    Button(item.rawValue) { panel = item }
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(Capsule().fill(panel == item ? Color.white.opacity(0.16) : .clear))
                        .popover(isPresented: Binding(get: { panel == item }, set: { if !$0 { panel = nil } }), arrowEdge: .bottom) {
                            panelView(item).frame(width: 300).padding(16)
                        }
                }
            }
            .padding(4)
            .background(Capsule().fill(.white.opacity(0.08)).overlay(Capsule().strokeBorder(.white.opacity(0.12))))
            Spacer()
            playerDots
        }
    }

    private var details: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                Text(previewing.category).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                Text(previewing.title).font(.system(size: 44, weight: .semibold, design: .serif))
                Text(previewing.summary).font(.system(size: 13)).foregroundStyle(.white.opacity(0.75)).frame(maxWidth: 420, alignment: .leading)
                HStack(spacing: 10) {
                    Button {
                        settings.style = previewing
                    } label: {
                        Label(settings.style == previewing ? "Selected" : "Select", systemImage: settings.style == previewing ? "checkmark" : "")
                            .labelStyle(.titleOnly)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22).padding(.vertical, 9)
                            .background(Capsule().fill(.white))
                    }
                    .buttonStyle(.plain)
                    Button {
                        if let index = settings.pinnedStyles.firstIndex(of: previewing) {
                            settings.pinnedStyles.remove(at: index)
                        } else {
                            settings.pinnedStyles.append(previewing)
                        }
                    } label: {
                        Image(systemName: settings.pinnedStyles.contains(previewing) ? "pin.fill" : "pin")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(.white.opacity(settings.pinnedStyles.contains(previewing) ? 0.3 : 0.12)))
                    }
                    .buttonStyle(.plain)
                    .help(settings.pinnedStyles.contains(previewing) ? "Unpin from the menu bar" : "Pin to the menu bar")
                }
                .padding(.top, 6)
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(styles, id: \.self) { style in
                    Circle().fill(.white.opacity(style == previewing ? 0.9 : 0.25)).frame(width: 6, height: 6)
                }
            }
        }
    }

    private func arrow(_ symbol: String, by step: Int) -> some View {
        Button {
            let index = styles.firstIndex(of: previewing) ?? 0
            previewing = styles[(index + step + styles.count) % styles.count]
        } label: {
            Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(.white.opacity(0.7))
                .frame(width: 44, height: 80).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - All styles

    private var allStyles: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("All styles").font(.system(size: 15, weight: .semibold)).padding(.leading, 26)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(styles, id: \.self) { style in tile(style) }
                }
                .padding(.horizontal, 26)
            }
        }
        .padding(.vertical, 16)
        .background(.black.opacity(0.35))
    }

    private func tile(_ style: Settings.Style) -> some View {
        Button { previewing = style } label: {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: style.tile, startPoint: .topLeading, endPoint: .bottomTrailing))
                Text(style.title).font(.system(size: 13, weight: .semibold)).padding(10)
                HStack(spacing: 4) {
                    if settings.style == style { Image(systemName: "checkmark.circle.fill") }
                    if settings.pinnedStyles.contains(style) { Image(systemName: "pin.fill") }
                }
                .font(.system(size: 11))
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .frame(width: 150, height: 86)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(style == previewing ? 0.9 : 0), lineWidth: 2))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Panels

    @ViewBuilder
    private func panelView(_ panel: Panel) -> some View {
        switch panel {
        case .size:
            VStack(alignment: .leading, spacing: 12) {
                Text("Size").font(.headline)
                Slider(value: $settings.sizeScale, in: 0.6...1.6)
                Picker("Text Size", selection: $settings.textSize) {
                    ForEach(Settings.TextSize.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Button("Reset") {
                    settings.sizeScale = 1
                    settings.textSize = .medium
                }
            }
        case .font:
            VStack(alignment: .leading, spacing: 4) {
                Text("Font").font(.headline).padding(.bottom, 6)
                ForEach(LyricFont.allCases) { font in
                    Button {
                        settings.font = font
                    } label: {
                        HStack {
                            Text(font.title).font(font.font(size: 17))
                            Spacer()
                            if settings.font == font { Image(systemName: "checkmark") }
                        }
                        .padding(.vertical, 5).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Text("The phone-screen styles always use Apple's own typeface.").font(.caption).foregroundStyle(.secondary).padding(.top, 6)
            }
        case .lockScreen:
            VStack(alignment: .leading, spacing: 10) {
                Text("Lock Screen").font(.headline)
                Toggle("Lyrics on the lock screen", isOn: $settings.showOnLockScreen).disabled(!coordinator.lockScreenAvailable)
                Toggle("Show lyrics while unlocked", isOn: $settings.showOnDesktop)
                Toggle("Keep the screen awake", isOn: $settings.keepAwakeWhenLocked)
                Toggle("Track name on the lock screen", isOn: $settings.showTrackName)
                Picker("On the desktop", selection: $settings.position) {
                    ForEach(Settings.Position.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Display", selection: $settings.displayID) {
                    Text("Main display").tag(UInt32(0))
                    ForEach(NSScreen.screens, id: \.self) { screen in
                        Text(screen.localizedName).tag(screen.displayID ?? 0)
                    }
                }
            }
            .toggleStyle(.switch)
        case .aesthetics:
            VStack(alignment: .leading, spacing: 10) {
                Text("Aesthetics").font(.headline)
                Toggle("Match the album cover", isOn: $settings.autoColors)
                Picker("Colors", selection: $settings.colorStyle) {
                    ForEach(Settings.ColorStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                SwiftUI.ColorPicker("Lyric text", selection: colorBinding(.lyric), supportsOpacity: false)
                SwiftUI.ColorPicker("Highlight", selection: colorBinding(.highlight), supportsOpacity: false)
                SwiftUI.ColorPicker("Secondary text", selection: colorBinding(.secondary), supportsOpacity: false)
                Divider()
                Toggle("Icons", isOn: $settings.showIcons)
                Toggle("Effects and easter eggs", isOn: $settings.funEffects)
                Toggle("Bounce to the beat", isOn: $settings.beatBounce)
                Toggle("React to the music", isOn: Binding(get: { settings.reactToMusic }, set: { on in
                    if on { coordinator.enableMusicReactions() } else { settings.reactToMusic = false }
                }))
                Toggle("Save energy", isOn: $settings.saveEnergy)
                Text("The phone-screen styles always use Apple's own colors.").font(.caption).foregroundStyle(.secondary)
            }
            .toggleStyle(.switch)
        }
    }

    private func colorBinding(_ role: Settings.ColorRole) -> Binding<Color> {
        Binding {
            let colors = settings.lyricColors(accents: session.artworkAccents)
            return (role == .lyric ? colors.lyric : role == .highlight ? colors.highlight : colors.secondary).color
        } set: { color in
            guard let picked = PaletteColor(NSColor(color)) else { return }
            settings.setCustomColor(picked, for: role, current: settings.lyricColors(accents: session.artworkAccents))
        }
    }

    // MARK: - Players

    private var playerDots: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 6) {
                ForEach(NowPlayingMonitor.Player.allCases, id: \.self) { player in
                    Button { playerPanel = player } label: {
                        HStack(spacing: 6) {
                            Image(systemName: player == .music ? "music.note" : "dot.radiowaves.left.and.right")
                                .font(.system(size: 12, weight: .semibold))
                            Circle().fill(state(of: player).color).frame(width: 7, height: 7)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(Capsule().fill(.white.opacity(0.08)).overlay(Capsule().strokeBorder(.white.opacity(0.12))))
                    }
                    .buttonStyle(.plain)
                    .help(player.displayName)
                    .popover(isPresented: Binding(get: { playerPanel == player }, set: { if !$0 { playerPanel = nil } }), arrowEdge: .bottom) {
                        checklist(player).frame(width: 300).padding(16)
                    }
                }
            }
        }
    }

    private struct PlayerState {
        var running: Bool
        var denied: Bool
        var playing: NowPlayingMonitor.Track?
        var color: Color { !running ? .gray : denied ? .orange : playing != nil ? .green : .yellow }
    }

    private func state(of player: NowPlayingMonitor.Player) -> PlayerState {
        let bundle = player == .music ? "com.apple.Music" : "com.spotify.client"
        let running = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundle }
        var denied = false
        if case .notAuthorized(let blocked) = coordinator.nowPlaying, blocked == player { denied = true }
        let playing = session.track?.player == player ? session.track : nil
        return PlayerState(running: running, denied: denied, playing: playing)
    }

    private func checklist(_ player: NowPlayingMonitor.Player) -> some View {
        let state = state(of: player)
        return VStack(alignment: .leading, spacing: 10) {
            Text(player.displayName).font(.headline)
            check("\(player.displayName) is open", ok: state.running)
            check("OpenLyrics can read what's playing", ok: state.running && !state.denied)
            check(state.playing.map { "Playing \($0.title)" } ?? "Nothing playing", ok: state.playing != nil)
            check(lyricsLine, ok: session.hasSyncedLyrics && state.playing != nil)
            if state.denied {
                Button("Allow access in System Settings…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                }
            }
            Divider()
            HStack {
                Text("Timing").font(.subheadline)
                Spacer()
                Button("Earlier") { settings.nudgeOffset(by: Settings.offsetStep) }
                Text(settings.syncOffset == 0 ? "In sync" : String(format: "%+.2f s", settings.syncOffset)).monospacedDigit().frame(width: 64)
                Button("Later") { settings.nudgeOffset(by: -Settings.offsetStep) }
            }
            Button("Reload Lyrics") { coordinator.reloadLyrics(bypassCache: true) }.disabled(state.playing == nil)
        }
    }

    private var lyricsLine: String {
        switch session.lookupState {
        case .idle: "Lyrics: waiting for a song"
        case .searching: "Looking for lyrics…"
        case .found(let kind, let source): "Lyrics found, \(kind == .wordSynced ? "word by word" : kind == .lineSynced ? "line by line" : "untimed") (\(source))"
        case .notFound: "No lyrics found for this song"
        case .unavailable: "Couldn't reach the lyric sources"
        }
    }

    private func check(_ text: String, ok: Bool) -> some View {
        Label(text, systemImage: ok ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(ok ? Color.green : .secondary)
            .font(.system(size: 13))
    }
}

/// A style playing on a built-in track, so it can be watched with no music on.
struct GalleryPreview: View {
    var style: Settings.Style
    @ObservedObject var settings: Settings
    var accents: [PaletteColor]

    private static let songs: (words: (Lyrics, StyleScript), chat: (Lyrics, StyleScript)) = {
        let words = DemoContent.lyrics, chat = DemoContent.chatLyrics
        return ((words, StyleScript(lyrics: words, scenes: .empty)), (chat, StyleScript(lyrics: chat, scenes: .empty)))
    }()

    @State private var began = Date()

    var body: some View {
        let native = style.kinetic?.category == .native
        let (lyrics, script) = native ? Self.songs.chat : Self.songs.words
        let length = (lyrics.lines.last?.end ?? 20) + 1.5
        // GeometryReader takes the space it's offered and never grows with what's inside, so a
        // wide style can't push the window's layout around.
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1 / 60)) { context in
                let time = context.date.timeIntervalSince(began).truncatingRemainder(dividingBy: length) + 0.5
                let colors = settings.lyricColors(accents: accents.isEmpty ? DemoContent.accents : accents)
                content(lyrics: lyrics, script: script, time: time, colors: colors, area: proxy.size)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .clipped()
        .onChange(of: style) { began = Date() }
    }

    @ViewBuilder
    private func content(lyrics: Lyrics, script: StyleScript, time: TimeInterval, colors: LyricColors, area: CGSize) -> some View {
        if let kinetic = style.kinetic {
            // Drawn at a size that fits the stage, rather than drawn big and scaled down.
            let wide = kinetic.category == .native ? 25.0 : 16.0
            let unit = 34 * kinetic.sizeFactor
            let fit = min(1, area.width / (unit * wide), area.height / (unit * (kinetic.height + 1))) * settings.sizeScale
            KineticStageView(style: kinetic, lyrics: lyrics, script: script, events: [], time: time, icons: settings.showIcons,
                             colors: colors, baseSize: max(4, unit * fit), beat: Beat.fromLyrics(words: script.entries.map(\.word),
                                                                                    lineStarts: script.entries.map { $0.index == 0 }, at: time))
        } else {
            LyricsStage(lyrics: lyrics, time: time, style: LyricsStyle(
                fontSize: 34 * settings.sizeScale, highlight: colors.highlight.color, glow: colors.lyric.color,
                showNextLine: true, backdrop: false, surface: .desktop
            ), caption: nil)
        }
    }
}
