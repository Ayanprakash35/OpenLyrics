import SwiftUI

/// The app's one screen: the lyrics full screen in the Stack or Lens style with the effects,
/// a faint bar with the song and the settings, and messages when there's nothing to show.
struct LyricsScreen: View {
    @ObservedObject var model: PadModel
    @ObservedObject var settings: PadSettings
    @State private var showSettings = false
    @State private var showBar = true

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                backdrop
                if model.status == .found, model.hasSyncedLyrics {
                    lyrics(in: geometry.size)
                } else {
                    message
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.easeInOut(duration: 0.25)) { showBar.toggle() } }
            .overlay(alignment: .top) {
                if showBar { bar.transition(.opacity) }
            }
        }
        .background(Color.black)
        .sheet(isPresented: $showSettings) {
            SettingsSheet(model: model, settings: settings)
        }
    }

    /// The cover, blurred and dark, so the screen carries the album's mood.
    private var backdrop: some View {
        ZStack {
            Color.black
            if let artwork = model.artwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 60)
                    .opacity(0.35)
                    .clipped()
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: model.artwork)
    }

    // MARK: - Lyrics

    private func lyrics(in size: CGSize) -> some View {
        let base = min(size.width / 12.5, size.height / 7) * settings.textSize.scale
        return TimelineView(.animation(minimumInterval: 1 / 60, paused: !model.isPlaying)) { _ in
            KineticStage(model: model, settings: settings, time: model.position(), base: base)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - The bar

    private var bar: some View {
        HStack(spacing: 14) {
            if let artwork = model.artwork {
                Image(uiImage: artwork).resizable().frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 6))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(model.track?.title ?? "OpenLyrics").font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if model.isDemo {
                Button("Stop demo") { model.stopDemo() }
                    .buttonStyle(.bordered)
            }
            Button {
                settings.lockScreenCard.toggle()
                model.refreshCard()
            } label: {
                Image(systemName: settings.lockScreenCard ? "lock.rectangle.stack.fill" : "lock.rectangle.stack")
            }
            .accessibilityLabel(settings.lockScreenCard ? "Hide lyrics on the lock screen" : "Show lyrics on the lock screen")
            Button { showSettings = true } label: { Image(systemName: "gearshape") }
                .accessibilityLabel("Settings")
        }
        .font(.title3)
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial.opacity(0.6), in: Capsule())
        .padding(.top, 8)
        .padding(.horizontal, 16)
        .environment(\.colorScheme, .dark)
    }

    private var subtitle: String {
        guard let track = model.track else { return statusText }
        return [track.artist, model.status == .found ? nil : statusText].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var statusText: String {
        switch model.status {
        case .needsAccess: "Needs access to Apple Music"
        case .denied: "No access to Apple Music"
        case .waiting: "Waiting for Apple Music"
        case .searching: "Finding the lyrics…"
        case .found: "Lyrics found"
        case .notFound: "No synced lyrics"
        case .unavailable: "Lyrics sources unreachable"
        }
    }

    // MARK: - Messages

    @ViewBuilder
    private var message: some View {
        VStack(spacing: 18) {
            Image(systemName: symbol)
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(.white.opacity(0.7))
            Text(headline).font(.title2.weight(.semibold))
            Text(detail).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
            switch model.status {
            case .needsAccess:
                Button("Allow access") { Task { await model.requestAccess() } }.buttonStyle(.borderedProminent)
            case .denied:
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(.borderedProminent)
            case .waiting:
                Button("Try the demo") { model.startDemo() }.buttonStyle(.bordered)
            default:
                EmptyView()
            }
        }
        .foregroundStyle(.white)
        .padding(32)
    }

    private var symbol: String {
        switch model.status {
        case .needsAccess, .denied: "music.note.list"
        case .waiting: "play.circle"
        case .searching: "text.magnifyingglass"
        case .found, .notFound: "text.badge.xmark"
        case .unavailable: "wifi.exclamationmark"
        }
    }

    private var headline: String {
        switch model.status {
        case .needsAccess: "See the lyrics of what you play"
        case .denied: "OpenLyrics can't see Apple Music"
        case .waiting: "Play a song in Apple Music"
        case .searching: "Finding the lyrics…"
        case .found, .notFound: "No synced lyrics for this song"
        case .unavailable: "Couldn't reach the lyrics sources"
        }
    }

    private var detail: String {
        switch model.status {
        case .needsAccess: "OpenLyrics needs to see which song Apple Music is playing, and where it is in it."
        case .denied: "Turn on Media & Apple Music for OpenLyrics in Settings."
        case .waiting: "The lyrics show here word by word, and on your lock screen."
        case .searching: model.track.map { "\($0.title) — \($0.artist)" } ?? ""
        case .found, .notFound: "LRCLIB and NetEase have no time-synced lyrics for it."
        case .unavailable: "Check the connection; OpenLyrics tries again with the next song."
        }
    }
}

/// The Stack or Lens words at one moment, with the effects around them and the bridge's
/// constellation taking over when one is running. The same composition as the Mac's overlay.
struct KineticStage: View {
    @ObservedObject var model: PadModel
    @ObservedObject var settings: PadSettings
    var time: TimeInterval?
    var base: CGFloat

    var body: some View {
        let colors = model.colors
        let events = settings.effects ? (time.map { model.sceneScript.active(at: $0) } ?? []) : []
        let constellation = events.first { $0.kind == .constellation }
        let stars = constellation.flatMap { model.constellations[$0.start] }
        let takeover = stars == nil ? 0 : (constellation?.envelope(at: time ?? 0) ?? 0)
        let handoff = ConstellationLayout.handoff(takeover)
        let beat = beat
        let words: [PlacedWord] = {
            guard let time, let lyrics = model.lyrics, handoff.words > 0 else { return [] }
            switch settings.style {
            case .lens: return LensLayout.words(in: model.lensEntries, starts: model.lensStarts, at: time, icons: settings.showIcons)
            case .stack: return StackLayout.words(in: lyrics, at: time, icons: settings.showIcons)
            }
        }()
        ZStack {
            KineticWordsView(words: words, colors: colors, baseSize: base, time: time ?? 0, beat: beat, drift: settings.style == .stack)
                .opacity(handoff.words)
            if let stars, let time, handoff.stars > 0 {
                ConstellationView(frame: ConstellationLayout.frame(nodes: stars, at: time), colors: colors,
                                  baseSize: base, time: time, beat: beat)
                    .frame(width: base * 16, height: base * 6)
                    .opacity(handoff.stars)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: base * (settings.style == .lens ? 5.4 : 3.8))
        .modifier(SceneLayers(events: events, time: time ?? 0, baseSize: base, colors: colors))
    }

    private var beat: Beat {
        guard settings.beatBounce, let time else { return .none }
        return Beat.fromLyrics(words: model.allWords, lineStarts: model.lineStartFlags, at: time)
    }
}

/// Settings, in a sheet.
struct SettingsSheet: View {
    @ObservedObject var model: PadModel
    @ObservedObject var settings: PadSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Look") {
                    Picker("Style", selection: $settings.style) {
                        ForEach(PadSettings.Style.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Text size", selection: $settings.textSize) {
                        ForEach(PadSettings.TextSize.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Each word its own album color", isOn: $settings.perWordColors)
                    Toggle("Icons", isOn: $settings.showIcons)
                    Toggle("Effects and easter eggs", isOn: $settings.effects)
                    Toggle("Bounce to the beat", isOn: $settings.beatBounce)
                }
                Section {
                    Toggle("Lyrics on the lock screen", isOn: $settings.lockScreenCard)
                    Picker("Card background", selection: $settings.cardBackground) {
                        Text("Clear").tag(PadSettings.CardBackground.clear)
                        Text("Frosted").tag(PadSettings.CardBackground.glass)
                        Text("Album color").tag(PadSettings.CardBackground.tinted)
                    }
                    Toggle("Box each word as it's sung", isOn: $settings.cardWordByWord)
                    CardPreview(state: model.cardPreview)
                } header: {
                    Text("Lock screen")
                } footer: {
                    if !model.cardIsAllowed {
                        Text("Live Activities are off for OpenLyrics. Turn them on in Settings › OpenLyrics.")
                    } else {
                        Text("Boxing each word updates the card many times a line; iPadOS may slow it down.")
                    }
                }
                Section("Timing") {
                    Stepper(value: $settings.syncOffset, in: -5...5, step: 0.25) {
                        Text(settings.syncOffset == 0 ? "In sync" : String(format: "%@%.2f s", settings.syncOffset > 0 ? "Sooner by " : "Later by ", abs(settings.syncOffset)))
                    }
                    Toggle("Keep the screen on", isOn: $settings.keepScreenOn)
                }
                Section {
                    if !model.isDemo {
                        Button("Play the demo") {
                            model.startDemo()
                            dismiss()
                        }
                    }
                } footer: {
                    Text("OpenLyrics sends a song's title, artist, album and length to LRCLIB and NetEase to find its lyrics, and to the iTunes catalog when Music has no cover.")
                }
            }
            .navigationTitle("OpenLyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .onChange(of: settings.lockScreenCard) { model.refreshCard() }
        .onChange(of: settings.cardBackground) { model.refreshCard() }
        .onChange(of: settings.cardWordByWord) { model.refreshCard() }
        .onChange(of: settings.perWordColors) { model.refreshCard() }
        .onChange(of: settings.showIcons) { model.refreshCard() }
        .onChange(of: settings.keepScreenOn) { UIApplication.shared.isIdleTimerDisabled = settings.keepScreenOn }
    }
}

/// The lock-screen card as it looks now, over a stand-in wallpaper.
struct CardPreview: View {
    var state: LyricsActivityAttributes.ContentState

    var body: some View {
        LockScreenLyrics(state: state)
            .background {
                switch state.background {
                case .clear: Color.clear
                case .glass: Rectangle().fill(.ultraThinMaterial)
                case .tinted: Color(hex: state.accent, darkenedBy: 0.72).opacity(0.75)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(14)
            .background(
                LinearGradient(colors: [Color(red: 0.16, green: 0.2, blue: 0.36), Color(red: 0.38, green: 0.2, blue: 0.3)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .listRowInsets(EdgeInsets())
            .environment(\.colorScheme, .dark)
    }
}
