import AppKit
import SwiftUI
import os


/// Command-line helpers for checking OpenLyrics without a player, run from the app bundle:
///
///     OpenLyrics.app/Contents/MacOS/OpenLyrics --lookup "Title" "Artist" [seconds]
///         Asks every lyrics source and prints what each found (kind, line count, timing),
///         never the lyrics themselves. Skips the cache.
///     OpenLyrics.app/Contents/MacOS/OpenLyrics --demo
///         Runs the app with built-in demo lyrics instead of following a player.
enum Diagnostics {
    static var isDemo: Bool { CommandLine.arguments.contains("--demo") }
    /// `--offscreen`: overlay windows are placed far off every screen, so rendering can be measured
    /// live without anything appearing.
    static var isOffscreen: Bool { CommandLine.arguments.contains("--offscreen") }

    /// Runs `--lookup` and exits, if that's what was asked for.
    static func runLookupIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--lookup"), arguments.count > flag + 2 else { return }
        let query = TrackQuery(
            title: arguments[flag + 1],
            artist: arguments[flag + 2],
            album: "",
            duration: arguments.count > flag + 3 ? Double(arguments[flag + 3]) : nil
        )
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            print("Looking up \"\(query.searchTitle)\" by \(query.searchArtist), length \(query.duration.map { "\($0) s" } ?? "unknown")")
            for provider in [LRCLibProvider(), NetEaseProvider(), KugouProvider()] as [any LyricsProvider] {
                do {
                    let match = try await provider.lyrics(for: query)
                    print("  \(provider.id.displayName): \(describe(match))")
                } catch {
                    print("  \(provider.id.displayName): \(error)")
                }
            }
            let result = await LyricsService(cache: nil).lookup(query, using: Set(LyricsProviderID.allCases))
            switch result {
            case .found(let lyrics): print("Chosen: \(lyrics.kind.rawValue) from \(lyrics.source)")
            case .notFound: print("Chosen: none (not found)")
            case .unavailable: print("Chosen: none (no source reachable)")
            }
            semaphore.signal()
        }
        semaphore.wait()
        exit(0)
    }

    /// Runs `--colors "Title" "Artist" ["Album"]` or `--colors <image file>` and exits, if asked:
    /// finds the cover (in the iTunes catalog, as for streamed songs) and prints the colors the
    /// lyrics would take from it.
    static func runColorsIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--colors"), arguments.count > flag + 1 else { return }
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            defer { semaphore.signal() }
            let first = arguments[flag + 1]
            let data: Data?
            if FileManager.default.fileExists(atPath: first) {
                data = try? Data(contentsOf: URL(fileURLWithPath: first))
            } else {
                guard arguments.count > flag + 2 else { print("usage: --colors \"Title\" \"Artist\" [\"Album\"]"); return }
                data = await ArtworkLookup.artwork(artist: arguments[flag + 2], album: arguments.count > flag + 3 ? arguments[flag + 3] : "", title: first)
            }
            guard let data else { print("No cover found"); return }
            guard let result = ColorExtractor.extract(fromImageData: data) else { print("Cover can't be decoded"); return }
            func describe(_ color: PaletteColor) -> String {
                let hsb = ColorExtractor.HSB(color)
                return "\(color.hex) (hue \(Int(hsb.hue * 360))°, saturation \(Int(hsb.saturation * 100))%)"
            }
            print("Cover: \(result.source)")
            print("Accents: " + result.accents.map(describe).joined(separator: ", "))
            let colors = LyricColors.fromArtwork(accents: result.accents)
            print("Words: " + colors.variants.map { $0.lyric.hex }.joined(separator: " "))
            print("Boxes: " + colors.variants.map { $0.highlight.hex }.joined(separator: " ") + ", box text \(colors.boxedText.hex)")
            print(colors == LyricColors.standard ? "→ standard colors (not from the cover)" : "→ from the cover")
        }
        semaphore.wait()
        exit(0)
    }

    /// Runs `--features` and exits, if asked: reads "Title<TAB>Artist" lines from standard input,
    /// finds each song's lyrics and cover, and prints which of OpenLyrics' features they set off —
    /// counts and names only, never the lyrics.
    static func runFeaturesIfRequested() {
        guard CommandLine.arguments.contains("--features") else { return }
        let songs = AnyIterator { readLine() }.compactMap { line -> (String, String)? in
            let parts = line.split(separator: "\t").map(String.init)
            return parts.count >= 2 ? (parts[0], parts[1]) : nil
        }
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            defer { semaphore.signal() }
            let service = LyricsService()
            for (title, artist) in songs {
                var report = ["\(title) — \(artist)"]
                let found = await service.lookup(TrackQuery(title: title, artist: artist, album: "", duration: nil),
                                                 using: Set(LyricsProviderID.allCases))
                if let cover = await ArtworkLookup.artwork(artist: artist, album: "", title: title),
                   let colors = ColorExtractor.extract(fromImageData: cover) {
                    report.append("cover: \(colors.source), \(colors.accents.count) colors")
                }
                guard case .found(let lyrics) = found, lyrics.isSynced else {
                    print((report + ["no synced lyrics"]).joined(separator: " | "))
                    continue
                }
                report.append(lyrics.kind == .wordSynced ? "word-timed" : "line-timed")
                let scenes = SceneDirector.script(for: lyrics, track: .init(title: title, artist: artist))
                var kinds: [String: Int] = [:]
                for event in scenes.events {
                    let name: String = switch event.kind {
                    case .vehicle(let vehicle): "vehicle \(vehicle.glyph)"
                    case .flag(let flag): "flag \(flag)"
                    default: "\(event.kind)"
                    }
                    kinds[name, default: 0] += 1
                }
                if EasterEggs.match(title: title, artist: artist) != nil { report.append("EASTER EGG") }
                if !kinds.isEmpty { report.append("effects: " + kinds.sorted { $0.key < $1.key }.map { "\($0.key)×\($0.value)" }.joined(separator: " ")) }
                let chat = ChatScript(lyrics: lyrics)
                let places = Set(chat.messages.compactMap(\.place))
                let tapbacks = chat.messages.compactMap(\.tapback).map { "\($0)" }
                let effects = chat.messages.compactMap(\.effect).map(\.rawValue)
                report.append("chat: \(chat.messages.filter { $0.side == .sent }.count)/\(chat.messages.count) sent, "
                    + "\(chat.messages.filter { $0.replyTo != nil }.count) replies, tapbacks [\(tapbacks.joined(separator: " "))], "
                    + "effects [\(effects.joined(separator: ", "))], places [\(places.sorted().joined(separator: "; "))]")
                let words = lyrics.lines.flatMap(\.words)
                let icons = words.filter { WordIcons.icon(for: $0.text) != nil }.count
                report.append("icons \(words.isEmpty ? 0 : 100 * icons / words.count)%")
                print(report.joined(separator: " | "))
            }
        }
        semaphore.wait()
        exit(0)
    }

    /// Runs `--poster-shot <file> <style> <song second>` and exits, if asked: plays a poster as the
    /// lock screen shows it, glow and glass clock included, in a window under everything else and
    /// off the visible screen, and saves what the window server made of it. `COVER=file` as below;
    /// `CHROME=0` leaves the clock and your name out.
    @MainActor
    static func runPosterShotIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--poster-shot"), arguments.count > flag + 3,
              let style = KineticStyle(rawValue: arguments[flag + 2]), let second = Double(arguments[flag + 3]),
              let screen = NSScreen.main else { return }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let data = ProcessInfo.processInfo.environment["COVER"].flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }
        let cover = data.flatMap { PosterCover(data: $0) } ?? .demo
        // `ALBUM=<page at music.apple.com>` plays that album's moving cover.
        let film = ProcessInfo.processInfo.environment["ALBUM"].flatMap { URL(string: $0) }.flatMap { page in
            waitFor { await MotionCover.film(for: page) }
        }
        let palette = data.flatMap { ColorExtractor.extract(fromImageData: $0)?.palette } ?? DemoContent.palette
        // `SCREEN=1180x820` stands in for another display, such as a Sidecar iPad.
        let wanted = (ProcessInfo.processInfo.environment["SCREEN"] ?? "").split(separator: "x").compactMap { Double($0) }
        let size = wanted.count == 2 ? CGSize(width: wanted[0], height: wanted[1]) : screen.frame.size
        let script = StyleScript(lyrics: demoLyrics, scenes: .empty)
        let began = Date()
        let look = PosterGlowLook.fromOpenGlow()
        let chrome = ProcessInfo.processInfo.environment["CHROME"] != "0"
        let view = TimelineView(.animation(minimumInterval: 1 / 60)) { context in
            ZStack {
                KineticStageView(style: style, lyrics: demoLyrics, script: script, events: [],
                                 time: second - 3 + context.date.timeIntervalSince(began), icons: true,
                                 colors: LyricColors.fromArtwork(accents: demoAccents), baseSize: 60, beat: .none, posterSize: size, cover: cover, film: film)
                if style == .cascade { PosterGlow(palette: palette, look: look, audio: nil, tick: context.date.timeIntervalSinceReferenceDate) }
                if chrome { PosterLockChrome(style: style, size: size, caption: "Song Title — Artist", showsAccount: wanted.count != 2) }
            }
        }
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        let cpuBefore = cpuSeconds()
        let length = ProcessInfo.processInfo.environment["SECONDS_EACH"].flatMap(Double.init) ?? 3
        RunLoop.main.run(until: began.addingTimeInterval(length))
        print(String(format: "%.0f%% of a core", (cpuSeconds() - cpuBefore) / length * 100))
        // Its own window, so no screen recording permission is involved.
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
           let image = unsafeBitCast(symbol, to: Capture.self)(.null, 8, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue() {
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: arguments[flag + 1]))
            print(arguments[flag + 1])
        }
        exit(0)
    }

    /// Runs `--song-change <folder> <style>` and exits, if asked: plays the overlay through a change
    /// of song off the visible screen, as slowly as a real one arrives (its lyrics, then its cover),
    /// and saves a picture every tenth of a second. `COVER` and `COVER2` are the two covers.
    /// `KIND=instrumental` makes the second song one, `KIND=from-instrumental` the first; `DESKTOP=1`
    /// draws the main display's overlay.
    @MainActor
    static func runSongChangeIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--song-change"), arguments.count > flag + 2,
              let style = Settings.Style(rawValue: arguments[flag + 2]), let defaults = UserDefaults(suiteName: "openlyrics-song-change") else { return }
        NSApplication.shared.setActivationPolicy(.prohibited)
        defaults.removePersistentDomain(forName: "openlyrics-song-change")
        func cover(_ name: String) -> (PosterCover, ArtworkPalette)? {
            guard let path = ProcessInfo.processInfo.environment[name], let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
                  let cover = PosterCover(data: data) else { return nil }
            return (cover, ColorExtractor.extract(fromImageData: data)?.palette ?? .fallback)
        }
        guard let first = cover("COVER"), let second = cover("COVER2") else { return }
        let settings = Settings(defaults: defaults), session = LyricsSession()
        settings.style = style
        func start(_ id: String, at position: TimeInterval) {
            session.begin(NowPlayingMonitor.Track(player: .music, id: id, title: "Song \(id)", artist: "Artist", album: ""))
            session.isPlaying = true
            session.clock = PlaybackClock(sample: .init(state: .playing, trackID: id, position: position, duration: demoDuration),
                                          at: ProcessInfo.processInfo.systemUptime)
        }
        let kind = ProcessInfo.processInfo.environment["KIND"], onDesktop = ProcessInfo.processInfo.environment["DESKTOP"] != nil
        let wordless = Lyrics(kind: .instrumental, lines: [], plainText: nil, source: "")
        start("One", at: 5)
        session.setLookup(.found(kind == "from-instrumental" ? wordless : demoLyrics))
        (session.cover, session.palette) = first
        let size = NSScreen.main?.frame.size ?? CGSize(width: 1440, height: 900)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        let hosting = NSHostingView(rootView: LyricsOverlayView(session: session, settings: settings, surface: onDesktop ? .desktop : .lockScreen))
        hosting.sizingOptions = []
        window.contentView = hosting
        window.setFrame(NSRect(x: -20000, y: -20000, width: size.width, height: size.height), display: true)
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        let began = Date()
        var steps: [(TimeInterval, () -> Void)] = [
            (0.2, { start("Two", at: 0) }), (0.45, { session.setLookup(.found(kind == "instrumental" ? wordless : demoLyrics)) }),
            (0.8, { (session.cover, session.palette) = second }),
        ]
        for frame in 0..<26 {
            RunLoop.main.run(until: began.addingTimeInterval(Double(frame) * 0.1))
            while let next = steps.first, Date().timeIntervalSince(began) >= next.0 - 0.01 { next.1(); steps.removeFirst() }
            capture(window, to: arguments[flag + 1] + String(format: "/%04.1f.png", Double(frame) * 0.1))
        }
        exit(0)
    }

    /// Runs `--power <style>` and exits, if asked: plays the lock screen's real overlay, paced as it
    /// is there, off the visible screen for `SECONDS_EACH` seconds, and prints the CPU it took.
    /// `COVER=file`; `KIND=instrumental` plays a song without words.
    @MainActor
    static func runPowerIfRequested() {
        let arguments = CommandLine.arguments, environment = ProcessInfo.processInfo.environment
        guard let flag = arguments.firstIndex(of: "--power"), arguments.count > flag + 1,
              let style = Settings.Style(rawValue: arguments[flag + 1]), let defaults = UserDefaults(suiteName: "openlyrics-power") else { return }
        NSApplication.shared.setActivationPolicy(.prohibited)
        defaults.removePersistentDomain(forName: "openlyrics-power")
        let settings = Settings(defaults: defaults), session = LyricsSession()
        settings.style = style
        settings.saveEnergy = environment["SAVE"] != nil
        session.begin(demoTrack)
        session.isPlaying = true
        session.setLookup(.found(environment["KIND"] == "instrumental" ? Lyrics(kind: .instrumental, lines: [], plainText: nil, source: "") : demoLyrics))
        if let data = environment["COVER"].flatMap({ try? Data(contentsOf: URL(fileURLWithPath: $0)) }), let cover = PosterCover(data: data) {
            session.cover = cover
            session.palette = ColorExtractor.extract(fromImageData: data)?.palette ?? .fallback
        } else {
            session.cover = .demo
        }
        func restart() {
            session.clock = PlaybackClock(sample: .init(state: .playing, trackID: demoTrack.id, position: 0, duration: demoDuration),
                                          at: ProcessInfo.processInfo.systemUptime)
        }
        restart()
        let again = Timer(timeInterval: demoDuration, repeats: true) { _ in MainActor.assumeIsolated { restart() } }
        RunLoop.main.add(again, forMode: .common)
        let size = NSScreen.main?.frame.size ?? CGSize(width: 1440, height: 900)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        let hosting = NSHostingView(rootView: LyricsOverlayView(session: session, settings: settings, surface: .lockScreen))
        hosting.sizingOptions = []
        window.contentView = hosting
        window.setFrame(NSRect(x: -20000, y: -20000, width: size.width, height: size.height), display: true)
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        let length = environment["SECONDS_EACH"].flatMap(Double.init) ?? 10
        // `COMPOSE=1` has the window server put the window together 30 times a second, as it does for
        // one in sight, so its share can be compared too.
        let compose = Timer(timeInterval: 1 / 30, repeats: true) { _ in MainActor.assumeIsolated { capture(window, to: nil) } }
        if environment["COMPOSE"] != nil { RunLoop.main.add(compose, forMode: .common) }
        let before = cpuSeconds(), energyBefore = cpuJoules()
        RunLoop.main.run(until: Date().addingTimeInterval(length))
        let watts = (cpuJoules() - energyBefore) / length
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        print(String(format: "%.3f W of CPU, %.0f%% of a core, %.0f MB", watts, (cpuSeconds() - before) / length * 100, Double(info.phys_footprint) / 1_048_576))
        if let path = environment["SHOT"] { capture(window, to: path) }
        exit(0)
    }

    /// What this process's work on the CPU has taken so far, by the chip's own count.
    private static func cpuJoules() -> Double {
        var info = rusage_info_v6()
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0) } }
        return Double(info.ri_energy_nj) / 1e9
    }

    /// Saves what the window server made of one of this process's own windows.
    @MainActor
    private static func capture(_ window: NSWindow, to path: String?) {
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
              let image = unsafeBitCast(symbol, to: Capture.self)(.null, 8, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue(), let path else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.6])?.write(to: URL(fileURLWithPath: path))
    }

    /// Runs `work` to its end from a command-line tool's main thread.
    @MainActor
    private static func waitFor<T: Sendable>(_ work: @escaping @Sendable () async -> T?) -> T? {
        let box = OSAllocatedUnfairLock<(done: Bool, value: T?)>(initialState: (false, nil))
        Task.detached { let value = await work(); box.withLock { $0 = (true, value) } }
        while !box.withLock({ $0.done }) { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        return box.withLock { $0.value }
    }

    private static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
    }

    /// Runs `--window-shot <file> [style]` and exits, if asked: opens the window far off every
    /// screen, lets the preview play for a moment, and saves a picture of it. Nothing appears.
    @MainActor
    static func runWindowShotIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--window-shot"), arguments.count > flag + 1 else { return }
        let defaults = UserDefaults(suiteName: "openlyrics.windowshot")!
        let settings = Settings(defaults: defaults)
        settings.mixEnabled = false
        if arguments.count > flag + 2, let style = Settings.Style(rawValue: arguments[flag + 2]) { settings.style = style }
        if arguments.count > flag + 2, arguments[flag + 2] == "mix" { settings.mixEnabled = true }
        let coordinator = LyricsCoordinator(settings: settings)
        NSApplication.shared.setActivationPolicy(.prohibited)
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 1220, height: 780), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: GalleryView(coordinator: coordinator, settings: settings, session: coordinator.session))
        host.sizingOptions = []
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        // How busy the window keeps the app while the preview plays.
        func cpu() -> Double {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        }
        let began = Date(), startCPU = cpu()
        RunLoop.main.run(until: Date().addingTimeInterval(Double(arguments.count > flag + 3 ? arguments[flag + 3] : "3") ?? 3))
        print(String(format: "Window: %.0f%% of a core", (cpu() - startCPU) / Date().timeIntervalSince(began) * 100))
        let bounds = host.bounds
        if let rep = host.bitmapImageRepForCachingDisplay(in: bounds) {
            host.cacheDisplay(in: bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: arguments[flag + 1]))
            print(arguments[flag + 1])
        }
        exit(0)
    }

    /// Runs `--snapshot <directory>` and exits, if asked: renders the overlay with the demo lyrics
    /// at a few moments, on the desktop and lock-screen layouts, into PNGs over a sample backdrop.
    /// (Offscreen rendering can't draw the desktop's frosted backdrop; a dark tint stands in.)
    @MainActor
    static func runSnapshotIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--snapshot"), arguments.count > flag + 1 else { return }
        let directory = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func save<V: View>(_ view: V, width: CGFloat, height: CGFloat, name: String) {
            let framed = ZStack {
                LinearGradient(colors: [Color(red: 0.07, green: 0.06, blue: 0.1), Color(red: 0.16, green: 0.1, blue: 0.16)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                view
            }
            .frame(width: width, height: height)
            let renderer = ImageRenderer(content: framed)
            renderer.scale = 2
            guard let image = renderer.cgImage else { return }
            let file = directory.appending(path: "\(name).png")
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file)
            print(file.path)
        }
        var colors = LyricColors.fromArtwork(accents: demoAccents)
        // `--gradient` renders the blended style; otherwise each word gets its own color.
        colors.perWord = !CommandLine.arguments.contains("--gradient")
        let stackBase = Settings.TextSize.medium.pointSize * 2.2
        for time in [1.12, 1.45, 2.3, 3.5, 5.15, 9.3, 10.4, 11.5] {
            let words = StackLayout.words(in: demoLyrics, at: time, icons: true)
            save(KineticWordsView(words: words, colors: colors, baseSize: stackBase, time: time, beat: .none, drift: true),
                 width: 1000, height: 440, name: String(format: "stack-%05.2f", time))
        }
        // A black-and-white cover's whites and silvers.
        var gray = LyricColors.fromArtwork(accents: [PaletteColor(red: 0.96, green: 0.96, blue: 0.96), PaletteColor(red: 0.76, green: 0.78, blue: 0.81)])
        gray.perWord = colors.perWord
        for time in [2.3, 3.5] {
            save(KineticWordsView(words: StackLayout.words(in: demoLyrics, at: time, icons: true), colors: gray, baseSize: stackBase, time: time, beat: .none, drift: true),
                 width: 1000, height: 440, name: String(format: "stack-gray-%05.2f", time))
        }
        // The window, with a coordinator that's never started.
        let idle = LyricsCoordinator(settings: Settings(defaults: UserDefaults(suiteName: "openlyrics.snapshot")!))
        save(GalleryView(coordinator: idle, settings: idle.settings, session: idle.session), width: 1120, height: 760, name: "window")
        let card = VStack(spacing: 0) {
            NowPlayingCard(title: "Word by Word", subtitle: "OpenLyrics Demo", status: "Word by word · NetEase",
                           tone: .good, artwork: nil, accent: colors.highlight.color)
            NowPlayingCard(title: "Nothing playing", subtitle: "Open Music or Spotify", status: "Waiting for a player",
                           tone: .quiet, artwork: nil, accent: colors.highlight.color)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.colorScheme, .dark)
        save(card, width: 290, height: 140, name: "menu-card")
        /// A moving style at one moment, composed as the overlay does it.
        func stage(_ style: KineticStyle, _ lyrics: Lyrics, _ script: StyleScript, _ events: [SceneEvent], at time: TimeInterval) -> KineticStageView {
            KineticStageView(style: style, lyrics: lyrics, script: script, events: events, time: time, icons: true, colors: colors,
                             baseSize: Settings.TextSize.medium.pointSize * style.sizeFactor, beat: .none)
        }
        let demoScript = StyleScript(lyrics: demoLyrics, scenes: .empty)
        for style in KineticStyle.allCases where style != .stack && style.category != .screens {
            for time in [2.3, 6.2, 11.3, 14.2] {
                save(stage(style, demoLyrics, demoScript, [], at: time), width: 1000, height: 520, name: String(format: "\(style.rawValue)-%05.2f", time))
            }
        }
        let chat = DemoContent.chatLyrics
        // Real maps load from MapKit; give them a few seconds before drawing.
        for place in ChatScript(lyrics: chat).messages.compactMap(\.place) { _ = MapSnapshots.shared.card(for: place) }
        MapSnapshots.shared.loadCity()
        let deadline = Date().addingTimeInterval(12)
        while Date() < deadline, MapSnapshots.shared.city == nil || MapSnapshots.shared.cards.isEmpty {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }
        print("maps: \(MapSnapshots.shared.cards.count) cards, city \(MapSnapshots.shared.city == nil ? "missing" : "loaded")")
        let chatScenes = SceneDirector.script(for: chat, track: .init(title: "Texts", artist: "OpenLyrics Demo"))
        let chatScript = StyleScript(lyrics: chat, scenes: chatScenes)
        for style in [KineticStyle.imessage, .money, .map, .notifications] {
            for time in [2.2, 7.6, 10.0, 13.0, 15.9, 19.6, 21.6, 26.6] {
                save(stage(style, chat, chatScript, chatScenes.active(at: time), at: time), width: 1000, height: style == .map ? 620 : 560,
                     name: String(format: "\(style.rawValue)-%05.2f", time))
            }
        }
        // The effects, on lyrics written to set them off, under a title with an easter egg.
        let script = SceneDirector.script(for: sceneLyrics, track: .init(title: "Viva la Vida", artist: "OpenLyrics Demo"))
        let sceneScript = StyleScript(lyrics: sceneLyrics, scenes: script)
        for time in [2.6, 6.6, 7.4, 10.2, 12.6, 15.4, 18.8, 22.4] {
            let view = stage(.stack, sceneLyrics, sceneScript, script.active(at: time), at: time)
            save(view, width: 1300, height: 560, name: String(format: "scene-%05.2f", time))
        }
        exit(0)
    }

    /// Runs `--frames <directory> <style> <from> <to> <step>` and exits, if asked: renders one
    /// moving style with the demo song at each moment in the range, to check motion frame by frame.
    @MainActor
    static func runFramesIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--frames"), arguments.count > flag + 5,
              let style = KineticStyle(rawValue: arguments[flag + 2]),
              let from = Double(arguments[flag + 3]), let to = Double(arguments[flag + 4]), let step = Double(arguments[flag + 5]), step > 0 else { return }
        let directory = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let script = StyleScript(lyrics: demoLyrics, scenes: .empty)
        let colors = LyricColors.fromArtwork(accents: demoAccents)
        let base = Settings.TextSize.medium.pointSize * style.sizeFactor
        // `SCREEN=1512x982` draws a poster filling a screen that size, clock and all; `COVER=file`
        // puts a picture behind Cascade.
        let environment = ProcessInfo.processInfo.environment
        let edges = (environment["SCREEN"] ?? "").split(separator: "x").compactMap { Double($0) }
        let screen = edges.count == 2 ? CGSize(width: edges[0], height: edges[1]) : nil
        let cover = environment["COVER"].flatMap { try? Data(contentsOf: URL(fileURLWithPath: $0)) }.flatMap { PosterCover(data: $0) }
            ?? (environment["COVER"] == "none" ? nil : PosterCover.demo)
        var time = from
        while time <= to + 0.0001 {
            let view = ZStack {
                KineticStageView(style: style, lyrics: demoLyrics, script: script, events: [], time: time, icons: true,
                                 colors: colors, baseSize: base, beat: .none, posterSize: screen, cover: cover)
                if let screen { PosterLockChrome(style: style, size: screen, caption: nil, forPicture: true) }
            }
                .frame(width: screen?.width ?? base * 17, height: screen?.height ?? base * (style.height + 0.6))
                .background(Color(white: 0.16))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            if let image = renderer.cgImage {
                let file = directory.appending(path: String(format: "f%06.3f.png", time))
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file)
            }
            time += step
        }
        print(directory.path)
        exit(0)
    }

    /// Runs `--live-benchmark [style]` and exits, if asked: draws each moving style in a real
    /// (offscreen) window for a few seconds of song at 60 fps, the way the overlay does, and prints
    /// how much of a CPU core it took — layout, text and display included.
    @MainActor
    static func runLiveBenchmarkIfRequested() {
        let arguments = CommandLine.arguments
        guard let flag = arguments.firstIndex(of: "--live-benchmark") else { return }
        let only = arguments.count > flag + 1 ? KineticStyle(rawValue: arguments[flag + 1]) : nil
        NSApplication.shared.setActivationPolicy(.prohibited)
        let script = StyleScript(lyrics: demoLyrics, scenes: .empty)
        let colors = LyricColors.fromArtwork(accents: demoAccents)
        final class Clock: ObservableObject, @unchecked Sendable { @Published var time: TimeInterval = 1 }
        struct Stage: View {
            @ObservedObject var clock: Clock
            var style: KineticStyle
            var script: StyleScript
            var colors: LyricColors
            var body: some View {
                KineticStageView(style: style, lyrics: Diagnostics.demoLyrics, script: script, events: [], time: clock.time, icons: true,
                                 colors: colors, baseSize: Settings.TextSize.large.pointSize * style.sizeFactor, beat: .none,
                                 posterSize: style.category == .posters ? CGSize(width: 1500, height: 900) : nil, cover: .demo)
            }
        }
        for style in KineticStyle.allCases where only == nil || style == only {
            let clock = Clock()
            let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 1500, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
            let host = NSHostingView(rootView: Stage(clock: clock, style: style, script: script, colors: colors))
            window.contentView = host
            window.orderFrontRegardless()
            // Play it for a few seconds the way the overlay does, ticking 60 times a second, and
            // see how much of a CPU core it took.
            func cpu() -> Double {
                var usage = rusage()
                getrusage(RUSAGE_SELF, &usage)
                return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
            }
            let seconds = Double(ProcessInfo.processInfo.environment["SECONDS_EACH"] ?? "3") ?? 3
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            let began = Date(), startCPU = cpu()
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { _ in
                MainActor.assumeIsolated { clock.time = 1 + Date().timeIntervalSince(began) }
            }
            RunLoop.main.add(timer, forMode: .common)
            RunLoop.main.run(until: began.addingTimeInterval(seconds))
            timer.invalidate()
            let share = (cpu() - startCPU) / Date().timeIntervalSince(began)
            window.orderOut(nil)
            print(String(format: "%@: %.0f%% of a core (%.1f ms a frame)", style.title, share * 100, share / 60 * 1000))
        }
        exit(0)
    }

    /// Runs `--benchmark` and exits, if asked: renders two seconds of each moving style
    /// offscreen at 60 fps and prints the time per frame, to compare rendering changes.
    @MainActor
    static func runBenchmarkIfRequested() {
        guard CommandLine.arguments.contains("--benchmark") else { return }
        let colors = LyricColors.fromArtwork(accents: demoAccents)
        let script = StyleScript(lyrics: demoLyrics, scenes: .empty)
        // "stack + rain" adds the heaviest effect, a whole song of rain.
        let rain = [SceneEvent(kind: .rain, start: 0, end: 60, seed: 7)]
        let runs = KineticStyle.allCases.map { ($0, $0.title, [SceneEvent]()) } + [(.stack, "Stack + rain", rain)]
        for (style, name, events) in runs {
            let clock = ContinuousClock()
            let began = clock.now
            let frames = 120
            for frame in 0..<frames {
                let time = 1.0 + Double(frame) / 60
                let view = KineticStageView(style: style, lyrics: demoLyrics, script: script, events: events, time: time,
                                            icons: true, colors: colors, baseSize: 75, beat: .none)
                    .frame(width: 1200, height: 500)
                _ = ImageRenderer(content: view).cgImage
            }
            let perFrame = (clock.now - began) / frames
            print("\(name): \(perFrame.formatted(.units(allowed: [.milliseconds], fractionalPart: .show(length: 2)))) per frame")
        }
        exit(0)
    }

    private static func describe(_ match: ProviderMatch?) -> String {
        guard let match else { return "nothing" }
        let lyrics = match.lyrics
        let sung = lyrics.lines.filter { !$0.isGap }
        let span = sung.first.map { first in "\(format(first.start))–\(format(sung.last?.end ?? first.end))" } ?? "-"
        let words = sung.flatMap(\.words)
        let withIcons = words.filter { WordIcons.icon(for: $0.text) != nil }.count
        let iconShare = words.isEmpty ? 0 : 100 * withIcons / words.count
        return "\(lyrics.kind.rawValue), \(sung.count) lines, \(words.count) words (\(iconShare)% with icons, \(script(of: words))), "
            + "\(span), confidence \(String(format: "%.2f", match.confidence))"
    }

    /// The writing system most of the words' letters belong to.
    private static func script(of words: [LyricWord]) -> String {
        var counts: [String: Int] = [:]
        for scalar in words.flatMap({ $0.text.unicodeScalars }) where CharacterSet.letters.contains(scalar) {
            let name: String = switch scalar.value {
            case 0x0900...0x097F: "Devanagari"
            case 0x0A00...0x0A7F: "Gurmukhi"
            case 0x0B80...0x0BFF: "Tamil"
            case 0x0C00...0x0C7F: "Telugu"
            case 0x0600...0x06FF: "Arabic"
            case 0x3040...0x30FF: "Japanese kana"
            case 0x4E00...0x9FFF: "Han"
            case 0xAC00...0xD7AF: "Hangul"
            case 0x0400...0x04FF: "Cyrillic"
            default: scalar.value < 0x0250 ? "Latin" : "other"
            }
            counts[name, default: 0] += 1
        }
        return counts.max { $0.value < $1.value }?.key ?? "no letters"
    }

    private static func format(_ seconds: TimeInterval) -> String {
        String(format: "%d:%04.1f", Int(seconds) / 60, seconds.truncatingRemainder(dividingBy: 60))
    }

    static var demoLyrics: Lyrics { DemoContent.lyrics }
    static var sceneLyrics: Lyrics { DemoContent.sceneLyrics }

    static let demoDuration: TimeInterval = 28
    static let demoTrack = NowPlayingMonitor.Track(player: .music, id: "demo", title: "Word by Word", artist: "OpenLyrics Demo", album: "")
    static var demoAccents: [PaletteColor] { DemoContent.accents }
    static let demoPalette = ArtworkPalette(primary: demoAccents[0], secondary: demoAccents[1], balance: 0.6)
}
