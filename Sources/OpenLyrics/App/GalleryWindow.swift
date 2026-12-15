import AppKit
import SwiftUI

/// OpenLyrics' window: the styles in their three groups, the selected one (or the mix) playing on a
/// built-in track, and the settings. While it's open, OpenLyrics shows in the Dock.
@MainActor
final class GalleryWindowController: NSWindowController, NSWindowDelegate {
    init(coordinator: LyricsCoordinator) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1220, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.title = "OpenLyrics"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 1000, height: 640)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: GalleryView(coordinator: coordinator, settings: coordinator.settings, session: coordinator.session))
        // The window sets its own size; measuring the whole view tree for it on every preview
        // frame is wasted work.
        host.sizingOptions = []
        window.contentView = host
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

/// The window's look for each group.
private extension KineticStyle.Category {
    var tint: [Color] {
        switch self {
        case .kinetic: [Color(red: 0.98, green: 0.55, blue: 0.35), Color(red: 0.86, green: 0.27, blue: 0.47)]
        case .scenes: [Color(red: 0.36, green: 0.84, blue: 0.66), Color(red: 0.16, green: 0.5, blue: 0.82)]
        case .screens: [Color(red: 0.42, green: 0.62, blue: 1), Color(red: 0.55, green: 0.36, blue: 0.95)]
        case .posters: [Color(red: 0.82, green: 0.94, blue: 0.27), Color(red: 0.2, green: 0.2, blue: 0.86)]
        }
    }
}

/// The window's contents: the styles down the left in their three groups, the selected one playing
/// in the middle, and the settings on the right.
struct GalleryView: View {
    let coordinator: LyricsCoordinator
    @ObservedObject var settings: Settings
    @ObservedObject var session: LyricsSession
    @ObservedObject private var outputDelay = OutputDelay.shared
    @State private var selection: Selection
    @State private var tab: Tab = .look
    @State private var playerPanel: NowPlayingMonitor.Player?

    enum Selection: Hashable {
        case style(Settings.Style)
        case mix
    }

    enum Tab: String, CaseIterable, Identifiable {
        case look = "Look", screen = "Screen", lyrics = "Lyrics"
        var id: String { rawValue }
    }

    init(coordinator: LyricsCoordinator, settings: Settings, session: LyricsSession) {
        self.coordinator = coordinator
        self.settings = settings
        self.session = session
        _selection = State(initialValue: settings.mixEnabled ? .mix : .style(settings.style))
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 248)
            Divider()
            VStack(spacing: 0) {
                nowPlaying
                Divider()
                stage
            }
            .frame(maxWidth: .infinity)
            Divider()
            inspector.frame(width: 300)
        }
        .background(Color(white: 0.09))
        .environment(\.colorScheme, .dark)
        .frame(minWidth: 1000, minHeight: 640)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Image(systemName: "quote.bubble.fill").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: KineticStyle.Category.kinetic.tint, startPoint: .top, endPoint: .bottom))
                    Text("OpenLyrics").font(.system(size: 15, weight: .bold, design: .rounded))
                    Spacer()
                    Text(AppInfo.version).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .padding(.top, 34)
                mixRows
                ForEach(KineticStyle.Category.allCases, id: \.self) { category in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Image(systemName: category.symbol)
                            Text(category.rawValue.uppercased()).tracking(0.8)
                            Spacer()
                            Text(category.summary).textCase(nil).foregroundStyle(.tertiary)
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 4)
                        ForEach(Settings.Style.allCases.filter { $0.category == category }, id: \.self) { style in
                            row(style)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .background(Color(white: 0.12))
    }

    /// The saved mixes, each with its own switch; the one chosen is the one that plays.
    private var mixRows: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "shuffle")
                Text("MIXES").tracking(0.8)
                Spacer()
                Button { settings.addMix(); selection = .mix } label: { Image(systemName: "plus") }
                    .buttonStyle(.plain)
                    .help("New mix")
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            ForEach(settings.mixes) { mix in
                mixRow(mix)
            }
        }
    }

    private func mixRow(_ mix: Settings.Mix) -> some View {
        let chosen = mix.id == settings.activeMixID
        let playing = chosen && settings.mixEnabled
        return Button {
            settings.activeMixID = mix.id
            selection = .mix
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "shuffle")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: [.pink, .orange, .teal], startPoint: .topLeading, endPoint: .bottomTrailing)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(mix.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    Text("\(mix.styles.count) style\(mix.styles.count == 1 ? "" : "s"), \(mix.every.title.lowercased())")
                        .font(.system(size: 10.5)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(get: { playing }, set: { on in
                    settings.activeMixID = mix.id
                    settings.mixEnabled = on
                }))
                .toggleStyle(.switch).controlSize(.mini).labelsHidden()
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selection == .mix && chosen ? Color.white.opacity(0.1) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func row(_ style: Settings.Style) -> some View {
        let inMix = settings.mixStyles.contains(style)
        return Button { selection = .style(style) } label: {
            HStack(spacing: 10) {
                Image(systemName: StatusMenuController.symbol(for: style))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: style.category.tint, startPoint: .topLeading, endPoint: .bottomTrailing)))
                Text(style.title).font(.system(size: 12.5)).lineLimit(1)
                Spacer(minLength: 4)
                if !settings.mixEnabled, settings.style == style {
                    Text("ON").font(.system(size: 9, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Capsule().fill(Color.green.opacity(0.8)))
                }
                if settings.mixEnabled || selection == .mix {
                    Button { toggleMix(style) } label: {
                        Image(systemName: inMix ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(inMix ? Color.pink : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(inMix ? "Take out of \(settings.activeMix.name)" : "Add to \(settings.activeMix.name)")
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selection == .style(style) ? Color.white.opacity(0.1) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggleMix(_ style: Settings.Style) {
        if let index = settings.mixStyles.firstIndex(of: style) {
            settings.mixStyles.remove(at: index)
        } else {
            settings.mixStyles.append(style)
        }
    }

    // MARK: - Now playing

    private var nowPlaying: some View {
        HStack(spacing: 12) {
            Group {
                if let artwork = session.artwork {
                    Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                } else {
                    LinearGradient(colors: KineticStyle.Category.screens.tint, startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay(Image(systemName: "music.note").foregroundStyle(.white))
                }
            }
            .frame(width: 38, height: 38)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(session.track?.title ?? "Nothing playing").font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(session.track.map { "\($0.artist) · \(lyricsLine)" } ?? "Play something in Music or Spotify")
                    .font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            playerDots
        }
        .padding(.horizontal, 18)
        .padding(.top, 30)
        .padding(.bottom, 12)
    }

    // MARK: - Stage

    private var stage: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: wallpaper, startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(RadialGradient(colors: [.black.opacity(0), .black.opacity(0.55)], center: .center, startRadius: 80, endRadius: 520))
                // A lock screen's clock, so the preview reads as the place the lyrics go.
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    VStack(spacing: 0) {
                        Text(context.date, format: .dateTime.weekday(.wide).month().day()).font(.system(size: 13, weight: .semibold))
                        Text(context.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                            .font(.system(size: 54, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.top, 16)
                }
                // The whole mock screen: posters fill it; the rest keep clear of the clock.
                GalleryPreview(style: previewStyle, mix: selection == .mix ? settings.mixStyles : nil, mixEvery: settings.mixEvery,
                               settings: settings, accents: session.artworkAccents, cover: session.cover, palette: session.cover == nil ? nil : session.palette,
                               film: session.film,
                               inset: EdgeInsets(top: 100, leading: 24, bottom: 24, trailing: 24))
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.1)))
            details
        }
        .padding(20)
    }

    private var previewStyle: Settings.Style {
        if case .style(let style) = selection { return style }
        return settings.mixStyles.first ?? settings.style
    }

    private var wallpaper: [Color] {
        switch selection {
        case .mix: [Color(red: 0.32, green: 0.12, blue: 0.3), Color(red: 0.08, green: 0.2, blue: 0.3)]
        case .style(let style): style.category.tint.map { $0.opacity(0.45) } + [Color(white: 0.05)]
        }
    }

    @ViewBuilder
    private var details: some View {
        switch selection {
        case .style(let style):
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(style.title).font(.system(size: 22, weight: .bold, design: .rounded))
                        Text(style.category.rawValue).font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Capsule().fill(LinearGradient(colors: style.category.tint, startPoint: .leading, endPoint: .trailing).opacity(0.35)))
                    }
                    Text(style.kinetic?.summary ?? "The plain one: a line fills in word by word, the next waiting underneath.")
                        .font(.system(size: 12.5)).foregroundStyle(.secondary)
                }
                Spacer()
                Button(settings.mixEnabled ? "Use Alone" : settings.style == style ? "In Use" : "Use Style") {
                    settings.style = style
                    settings.mixEnabled = false
                }
                .buttonStyle(.borderedProminent)
                .disabled(!settings.mixEnabled && settings.style == style)
                Toggle(isOn: Binding(get: { settings.mixStyles.contains(style) }, set: { _ in toggleMix(style) })) {
                    Label("Mix", systemImage: "shuffle")
                }
                .toggleStyle(.button)
                Toggle(isOn: Binding(get: { settings.pinnedStyles.contains(style) }, set: { pin in
                    if pin { settings.pinnedStyles.append(style) } else { settings.pinnedStyles.removeAll { $0 == style } }
                })) {
                    Image(systemName: "pin")
                }
                .toggleStyle(.button)
                .help("Show in the menu bar menu")
            }
        case .mix:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TextField("Name", text: Binding(get: { settings.activeMix.name }, set: { name in
                        settings.activeMix.name = name.isEmpty ? "Mix" : name
                    }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .frame(maxWidth: 260)
                    if settings.mixes.count > 1 {
                        Button(role: .destructive) { settings.removeMix(settings.activeMixID) } label: { Image(systemName: "trash") }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .help("Delete this mix")
                    }
                    Spacer()
                    Picker("", selection: $settings.mixEvery) {
                        ForEach(Settings.MixInterval.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                    Toggle("Shuffle", isOn: $settings.mixShuffle).toggleStyle(.checkbox)
                    Toggle("On", isOn: $settings.mixEnabled).toggleStyle(.switch)
                }
                Text(settings.mixStyles.count < 2 ? "Pick two or more styles with the circles in the list. Each keeps its own size." : "Switches between these, \(settings.mixEvery.title.lowercased()), each at its own size:")
                    .font(.system(size: 12.5)).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(settings.mixStyles, id: \.self) { style in
                            HStack(spacing: 5) {
                                Text(style.title)
                                Button { toggleMix(style) } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Capsule().fill(LinearGradient(colors: style.category.tint, startPoint: .leading, endPoint: .trailing).opacity(0.4)))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Inspector

    private var inspector: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 14)
            .padding(.top, 34)
            .padding(.bottom, 6)
            Form {
                switch tab {
                case .look: lookTab
                case .screen: screenTab
                case .lyrics: lyricsTab
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
        }
        .background(Color(white: 0.12))
    }

    /// Under the sizes: what the per-style size does, or how to get to it.
    private var typeFooter: String {
        if case .style(let style) = selection {
            return "Scale sizes every style; \(style.title) size is for this one alone, and goes with it into a mix."
        }
        return "Pick a style in the list to give it a size of its own."
    }

    @ViewBuilder
    private var lookTab: some View {
        Section {
            Picker("Font", selection: $settings.font) {
                ForEach(LyricFont.allCases) { Text($0.title).font($0.font(size: 13)).tag($0) }
            }
            Picker("Size", selection: $settings.textSize) {
                ForEach(Settings.TextSize.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            HStack {
                Slider(value: $settings.sizeScale, in: 0.6...1.6) { Text("Scale") }
                Button("Reset") { settings.sizeScale = 1 }.controlSize(.small)
            }
            if case .style(let style) = selection {
                HStack {
                    Slider(value: Binding(get: { settings.scale(for: style) }, set: { settings.setScale($0, for: style) }), in: 0.5...1.8) {
                        Text("\(style.title) size")
                    }
                    Button("Reset") { settings.setScale(1, for: style) }.controlSize(.small)
                        .disabled(settings.scale(for: style) == 1)
                }
            }
        } header: {
            Text("Type")
        } footer: {
            Text(typeFooter).font(.caption).foregroundStyle(.secondary)
        }
        Section {
            Toggle("Match the album cover", isOn: $settings.autoColors)
            Picker("Colors", selection: $settings.colorStyle) {
                ForEach(Settings.ColorStyle.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            SwiftUI.ColorPicker("Lyric text", selection: colorBinding(.lyric), supportsOpacity: false)
            SwiftUI.ColorPicker("Highlight", selection: colorBinding(.highlight), supportsOpacity: false)
            SwiftUI.ColorPicker("Secondary text", selection: colorBinding(.secondary), supportsOpacity: false)
        } header: {
            Text("Color")
        } footer: {
            Text("Screens keep Apple's own colors and typeface; posters keep their own.").font(.caption).foregroundStyle(.secondary)
        }
        Section("Motion") {
            Toggle("Icons", isOn: $settings.showIcons)
            Toggle("Effects and easter eggs", isOn: $settings.funEffects)
            Toggle("Bounce to the beat", isOn: $settings.beatBounce)
            Toggle("React to the music", isOn: Binding(get: { settings.reactToMusic }, set: { on in
                if on { coordinator.enableMusicReactions() } else { settings.reactToMusic = false }
            }))
            Toggle("Moving album covers", isOn: $settings.motionCovers)
                .help("Cascade plays the moving cover Apple Music has for some albums. It's still with Save Energy, Low Power Mode or Reduce Motion on.")
            Toggle("Album cover when there are no lyrics", isOn: $settings.wordlessCovers)
                .help("An instrumental, or a song whose lyrics can't be found, shows just its cover, filling the lock screen or a second display. Off shows nothing.")
            Toggle("Save energy", isOn: $settings.saveEnergy)
        }
    }

    @ViewBuilder
    private var screenTab: some View {
        Section("Lock screen") {
            Toggle("Lyrics on the lock screen", isOn: $settings.showOnLockScreen).disabled(!coordinator.lockScreenAvailable)
            Toggle("Track name above them", isOn: $settings.showTrackName)
            Toggle("Clock and name over posters", isOn: $settings.posterChrome)
                .help("Posters fill the lock screen; this draws its clock, date and your name back on top.")
            Toggle("Keep the screen awake", isOn: $settings.keepAwakeWhenLocked)
                .help("Keeps your Mac and its display from sleeping while lyrics show on the lock screen. Uses more battery.")
        }
        Section("Desktop") {
            Toggle("Show lyrics while unlocked", isOn: $settings.showOnDesktop)
            Picker("Position", selection: $settings.position) {
                ForEach(Settings.Position.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Display", selection: $settings.displayID) {
                Text("Main display").tag(UInt32(0))
                ForEach(NSScreen.screens, id: \.self) { screen in
                    Text(screen.localizedName).tag(screen.displayID ?? 0)
                }
            }
            Toggle("Posters fill a second display", isOn: $settings.posterFillsDisplay)
                .help("On an extra display, such as an iPad over Sidecar, posters cover the whole screen. On the main display they stay a card.")
        }
        Section {
            Button("Preview on the lock screen") { coordinator.previewLockScreen() }
                .disabled(!coordinator.lockScreenAvailable || !(session.hasSyncedLyrics || (session.isWordless && settings.wordlessCovers)))
        }
    }

    static func describeOffset(_ offset: TimeInterval) -> String {
        offset == 0 ? "In sync" : offset > 0 ? String(format: "%.2f s sooner", offset) : String(format: "%.2f s later", -offset)
    }

    /// What the lyrics wait for: the sound's trip to your ears.
    private var outputDelayNote: String {
        let name = outputDelay.deviceName.isEmpty ? "this output" : outputDelay.deviceName
        let wait = String(format: "%.2f s", outputDelay.seconds)
        return settings.matchOutputDelay
            ? "Lyrics wait \(wait) for \(name) to play the sound. Sooner or later for this song is remembered for it alone."
            : "\(name) plays the sound \(wait) after the player. Sooner or later for this song is remembered for it alone."
    }

    @ViewBuilder
    private var lyricsTab: some View {
        Section {
            if let track = session.track {
                Stepper(value: Binding(get: { settings.songOffset(for: track.identity) },
                                       set: { settings.nudgeSongOffset(by: $0 - settings.songOffset(for: track.identity), for: track.identity) }),
                        in: Settings.offsetRange, step: Settings.offsetStep) {
                    LabeledContent("This song", value: Self.describeOffset(settings.songOffset(for: track.identity)))
                }
            }
            Stepper(value: Binding(get: { settings.syncOffset }, set: { settings.syncOffset = $0 }), in: Settings.offsetRange, step: Settings.offsetStep) {
                LabeledContent("Every song", value: Self.describeOffset(settings.syncOffset))
            }
            Toggle("Match headphone delay", isOn: $settings.matchOutputDelay)
            Button("Reload lyrics") { coordinator.reloadLyrics(bypassCache: true) }.disabled(session.track == nil)
        } header: {
            Text("Timing")
        } footer: {
            Text(outputDelayNote).font(.footnote).foregroundStyle(.secondary)
        }
        Section("Sources") {
            ForEach(LyricsProviderID.allCases, id: \.self) { source in
                Toggle(source.displayName, isOn: setBinding(source, \.providers))
            }
        }
        Section("Players") {
            ForEach(NowPlayingMonitor.Player.allCases, id: \.self) { player in
                Toggle(player.displayName, isOn: setBinding(player, \.players))
            }
        }
        Section {
            Toggle("Open at login", isOn: Binding(get: { LaunchAtLogin.state == .enabled }, set: { LaunchAtLogin.setEnabled($0) }))
            Button("Clear the lyrics cache") { coordinator.clearLyricsCache() }
        }
    }

    private func setBinding<Value: Hashable>(_ value: Value, _ keyPath: ReferenceWritableKeyPath<Settings, Set<Value>>) -> Binding<Bool> {
        Binding {
            settings[keyPath: keyPath].contains(value)
        } set: { on in
            if on { settings[keyPath: keyPath].insert(value) } else { settings[keyPath: keyPath].remove(value) }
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
                            Circle().fill(state(of: player).color).frame(width: 7, height: 7)
                            Text(player.displayName).font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(.white.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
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
        return PlayerState(running: running, denied: denied, playing: session.track?.player == player ? session.track : nil)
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
        }
    }

    private var lyricsLine: String {
        switch session.lookupState {
        case .idle: "waiting for a song"
        case .searching: "looking for lyrics…"
        case .found(let kind, _): kind == .wordSynced ? "lyrics word by word" : kind == .lineSynced ? "lyrics line by line" : "lyrics without timing"
        case .notFound: "no lyrics found"
        case .unavailable: "lyric sources unreachable"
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
    /// Styles to switch between instead, for previewing Mix.
    var mix: [Settings.Style]? = nil
    var mixEvery: Settings.MixInterval = .twoLines
    @ObservedObject var settings: Settings
    var accents: [PaletteColor]
    /// The playing song's cover; the demo's stands in without one.
    var cover: PosterCover? = nil
    var palette: ArtworkPalette? = nil
    var film: URL? = nil
    /// Margin the styles other than posters keep inside the preview.
    var inset = EdgeInsets()

    private static let songs: (words: (Lyrics, StyleScript), chat: (Lyrics, StyleScript)) = {
        let words = DemoContent.lyrics, chat = DemoContent.chatLyrics
        return ((words, StyleScript(lyrics: words, scenes: .empty)), (chat, StyleScript(lyrics: chat, scenes: .empty)))
    }()

    @State private var began = Date()
    @State private var isSeen = true
    @State private var glowLook = PosterGlowLook.fromOpenGlow()

    var body: some View {
        // Mix plays the word song; a phone screen alone plays the chat song.
        let native = mix == nil && style.kinetic?.category == .screens
        let (lyrics, script) = native ? Self.songs.chat : Self.songs.words
        let length = (lyrics.lines.last?.end ?? 20) + 1.5
        // GeometryReader takes the space it's offered and never grows with what's inside, so a
        // wide style can't push the window's layout around.
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !isSeen)) { context in
                let time = context.date.timeIntervalSince(began).truncatingRemainder(dividingBy: length) + 0.5
                let colors = settings.lyricColors(accents: accents.isEmpty ? DemoContent.accents : accents)
                mixed(lyrics: lyrics, script: script, time: time, colors: colors, area: proxy.size)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .clipped()
        .onChange(of: style) { began = Date() }
        // Nothing to play for behind other windows, or with the window closed.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
            guard let window = note.object as? NSWindow, window.delegate is GalleryWindowController else { return }
            isSeen = window.occlusionState.contains(.visible)
        }
    }

    @ViewBuilder
    private func mixed(lyrics: Lyrics, script: StyleScript, time: TimeInterval, colors: LyricColors, area: CGSize) -> some View {
        if let mix, mix.count > 1,
           let pick = StyleMix.pick(mix, every: mixEvery == .song ? .twoLines : mixEvery, shuffle: false, lyrics: lyrics,
                                    verses: StyleMix.verses(of: lyrics), track: "preview", at: time) {
            let over = Motion.smooth(pick.since, duration: StyleMix.crossfade)
            ZStack {
                if let previous = pick.previous, over < 1 {
                    content(previous, lyrics: lyrics, script: script, time: time, colors: colors, area: area).opacity(1 - over)
                }
                content(pick.current, lyrics: lyrics, script: script, time: time, colors: colors, area: area).opacity(pick.previous == nil ? 1 : over)
            }
        } else {
            content(style, lyrics: lyrics, script: script, time: time, colors: colors, area: area)
        }
    }

    @ViewBuilder
    private func content(_ style: Settings.Style, lyrics: Lyrics, script: StyleScript, time: TimeInterval, colors: LyricColors, area: CGSize) -> some View {
        if let kinetic = style.kinetic, kinetic.category == .posters {
            // Posters fill the screen, as they do on the lock screen.
            let zoom = settings.sizeScale * settings.scale(for: style)
            let page = kinetic == .cascade ? 1 : zoom
            let scale = area.height / max(1, NSScreen.main?.frame.height ?? area.height)
            ZStack {
                KineticStageView(style: kinetic, lyrics: lyrics, script: script, events: [], time: time, icons: settings.showIcons,
                                 colors: colors, baseSize: 34, beat: .none,
                                 posterSize: CGSize(width: area.width * page, height: area.height * page),
                                 posterZoom: zoom / page, cover: cover ?? PosterCover.demo, film: CoverFilm.allowed(settings) ? film : nil)
                    .frame(width: area.width, height: area.height)
                if kinetic == .cascade {
                    PosterGlow(palette: palette ?? DemoContent.palette, look: glowLook, audio: nil, tick: time, scale: scale)
                        .allowsHitTesting(false)
                }
                if settings.posterChrome {
                    PosterLockChrome(style: kinetic, size: area, scale: scale, caption: settings.showTrackName ? "Song Title — Artist" : nil)
                }
            }
        } else {
            inner(style, lyrics: lyrics, script: script, time: time, colors: colors,
                  area: CGSize(width: max(1, area.width - inset.leading - inset.trailing), height: max(1, area.height - inset.top - inset.bottom)))
                .padding(inset)
        }
    }

    @ViewBuilder
    private func inner(_ style: Settings.Style, lyrics: Lyrics, script: StyleScript, time: TimeInterval, colors: LyricColors, area: CGSize) -> some View {
        if let kinetic = style.kinetic {
            // Drawn at a size that fits the stage, rather than drawn big and scaled down.
            let wide = kinetic.category == .screens ? 22.0 : 13.0
            let unit = 34 * kinetic.sizeFactor
            let fit = min(1, area.width / (unit * wide), area.height / (unit * (kinetic.height + 1))) * settings.sizeScale * settings.scale(for: style)
            KineticStageView(style: kinetic, lyrics: lyrics, script: script, events: [], time: time, icons: settings.showIcons,
                             colors: colors, baseSize: max(4, unit * fit), beat: Beat.fromLyrics(words: script.entries.map(\.word),
                                                                                    lineStarts: script.entries.map { $0.index == 0 }, at: time))
        } else {
            LyricsStage(lyrics: lyrics, time: time, style: LyricsStyle(
                fontSize: 34 * settings.sizeScale * settings.scale(for: style), highlight: colors.highlight.color, glow: colors.lyric.color,
                showNextLine: true, backdrop: false, surface: .desktop
            ), caption: nil)
        }
    }
}
