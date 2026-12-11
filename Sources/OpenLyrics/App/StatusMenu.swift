import AppKit
import SwiftUI

/// A menu item that runs a closure, with an optional SF Symbol beside its title.
private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, symbol: String? = nil, key: String = "", modifiers: NSEvent.ModifierFlags = .command,
         checked: Bool? = nil, enabled: Bool = true, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        keyEquivalentModifierMask = modifiers
        if let checked { state = checked ? .on : .off }
        isEnabled = enabled
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }

    required init(coder: NSCoder) {
        fatalError("ActionItem does not support NSCoder")
    }

    @objc private func run() {
        handler()
    }
}

/// The card at the top of the menu: the cover, the track, and where its lyrics stand.
struct NowPlayingCard: View {
    enum Tone { case good, busy, quiet, problem }

    var title: String
    var subtitle: String
    var status: String
    var tone: Tone
    var artwork: NSImage?
    var accent: Color

    var body: some View {
        HStack(spacing: 11) {
            cover
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 5) {
                    Circle().fill(toneColor).frame(width: 6, height: 6)
                    Text(status)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.top, 1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(width: 290, alignment: .leading)
    }

    @ViewBuilder
    private var cover: some View {
        if let artwork {
            Image(nsImage: artwork)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
        } else {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [accent.opacity(0.85), accent.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 46, height: 46)
                .overlay(Image(systemName: "quote.bubble.fill").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white))
        }
    }

    private var toneColor: Color {
        switch tone {
        case .good: .green
        case .busy: .orange
        case .quiet: .gray
        case .problem: .red
        }
    }
}

/// The menu-bar icon and its menu: a now-playing card, the window, your pinned styles and a few
/// quick switches. Every other setting lives in the window. Rebuilt each time it opens, so it
/// always shows the current state.
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let coordinator: LyricsCoordinator
    private let statusItem: NSStatusItem
    private let menu = NSMenu()

    private var settings: Settings { coordinator.settings }
    private var session: LyricsSession { coordinator.session }

    init(coordinator: LyricsCoordinator) {
        self.coordinator = coordinator
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        updateIcon()
        coordinator.onChange = { [weak self] in self?.updateIcon() }
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let symbol: String
        switch coordinator.nowPlaying {
        case .notAuthorized: symbol = "exclamationmark.bubble"
        case .playing where session.hasSyncedLyrics: symbol = "quote.bubble.fill"
        default: symbol = "quote.bubble"
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "OpenLyrics")
        image?.isTemplate = true
        button.image = image
        button.toolTip = "OpenLyrics — \(statusLine)"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(cardItem())
        for item in attentionItems() { menu.addItem(item) }
        menu.addItem(.separator())

        menu.addItem(ActionItem("Open OpenLyrics…", symbol: "macwindow", key: ",") { [weak self] in self?.openWindow() })
        menu.addItem(.separator())

        // The styles you've pinned in the window, to switch mid-song. Everything else is in the window.
        menu.addItem(.sectionHeader(title: "Styles"))
        if settings.pinnedStyles.isEmpty {
            let hint = NSMenuItem(title: "Pin styles in the window to switch from here", action: nil, keyEquivalent: "")
            hint.isEnabled = false
            menu.addItem(hint)
        }
        for style in settings.pinnedStyles {
            menu.addItem(ActionItem(style.title, symbol: Self.symbol(for: style), checked: !settings.mixEnabled && settings.style == style) { [weak self] in
                self?.settings.style = style
                self?.settings.mixEnabled = false
            })
        }
        let mixes = settings.mixes.filter { $0.styles.count > 1 }
        if mixes.count == 1, settings.mixes.count == 1 {
            menu.addItem(toggle("Mix \(settings.mixStyles.count) Styles", symbol: "shuffle", \.mixEnabled))
        } else {
            // Several mixes: each by name; choosing the one playing turns Mix off.
            for mix in mixes {
                let playing = settings.mixEnabled && settings.activeMixID == mix.id
                menu.addItem(ActionItem(mix.name, symbol: "shuffle", checked: playing) { [weak self] in
                    guard let self else { return }
                    self.settings.activeMixID = mix.id
                    self.settings.mixEnabled = !playing
                })
            }
        }
        menu.addItem(.separator())

        let lockItem = toggle("Lyrics on Lock Screen", symbol: "lock.display", \.showOnLockScreen)
        lockItem.isEnabled = coordinator.lockScreenAvailable
        menu.addItem(lockItem)
        menu.addItem(toggle("Show While Unlocked", symbol: "desktopcomputer", \.showOnDesktop))
        menu.addItem(ActionItem("Reload Lyrics", symbol: "arrow.clockwise", key: "r", enabled: session.track != nil) { [weak self] in
            self?.coordinator.reloadLyrics(bypassCache: true)
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Quit OpenLyrics", symbol: "xmark.circle", key: "q") {
            NSApp.terminate(nil)
        })
    }

    private var gallery: GalleryWindowController?

    private func openWindow() {
        if gallery == nil { gallery = GalleryWindowController(coordinator: coordinator) }
        gallery?.show()
    }

    static func symbol(for style: Settings.Style) -> String {
        switch style {
        case .stack: "square.stack.3d.up"
        case .lens: "circle.circle"
        case .globe: "globe"
        case .constellation: "sparkles"
        case .wave: "water.waves"
        case .spotlight: "light.max"
        case .imessage: "message.fill"
        case .visual: "photo.stack"
        case .fisheyeVisual: "circle.circle.fill"
        case .codestyle, .codestyleVisual: "chevron.left.forwardslash.chevron.right"
        case .branches: "point.3.connected.trianglepath.dotted"
        case .web: "circle.hexagongrid"
        case .money: "dollarsign.circle"
        case .map: "map"
        case .notifications: "app.badge"
        case .cascade: "arrow.down.to.line"
        case .cascadeNight: "moon.stars"
        case .marker: "highlighter"
        case .ticker: "textbox"
        case .billboard: "textformat.size.larger"
        case .lines: "text.alignleft"
        }
    }

    // MARK: - Now playing

    private func cardItem() -> NSMenuItem {
        let track = session.track
        let title: String = {
            if let track, !track.title.isEmpty { return track.title }
            switch coordinator.nowPlaying {
            case .noPlayer: return "Nothing playing"
            case .notAuthorized(let player): return "Can't read \(player.displayName)"
            default: return track == nil ? "Nothing playing" : "Unknown track"
            }
        }()
        let subtitle = track?.artist ?? (coordinator.nowPlaying == .noPlayer ? "Open Music or Spotify" : "")
        let colors = settings.lyricColors(accents: session.artworkAccents)
        let card = NowPlayingCard(
            title: title, subtitle: subtitle, status: statusLine, tone: tone,
            artwork: session.artwork, accent: colors.highlight.color
        )
        let host = NSHostingView(rootView: card)
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let item = NSMenuItem()
        item.view = host
        return item
    }

    /// Actions that need the user: access to a player, or retrying unreachable lyrics services.
    private func attentionItems() -> [NSMenuItem] {
        if case .notAuthorized = coordinator.nowPlaying {
            return [
                ActionItem("Allow Access in System Settings…", symbol: "hand.raised") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                        NSWorkspace.shared.open(url)
                    }
                },
                ActionItem("Try Again", symbol: "arrow.clockwise") { [weak self] in self?.coordinator.refreshNowPlaying() },
            ]
        }
        if session.lookupState == .unavailable {
            return [ActionItem("Try Again", symbol: "arrow.clockwise") { [weak self] in self?.coordinator.reloadLyrics(bypassCache: true) }]
        }
        return []
    }

    private var tone: NowPlayingCard.Tone {
        switch coordinator.nowPlaying {
        case .notAuthorized: return .problem
        case .stopped, .noPlayer: return .quiet
        default: break
        }
        switch session.lookupState {
        case .found(.wordSynced, _), .found(.lineSynced, _): return .good
        case .searching: return .busy
        case .unavailable: return .problem
        default: return .quiet
        }
    }

    /// One line describing what OpenLyrics is doing.
    private var statusLine: String {
        switch coordinator.nowPlaying {
        case .stopped: return "Starting…"
        case .noPlayer: return "Waiting for a player"
        case .notAuthorized(let player): return "No access to \(player.displayName)"
        case .notPlaying where session.track == nil: return "Nothing playing"
        default: break
        }
        switch session.lookupState {
        case .idle: return "Nothing playing"
        case .searching: return "Looking for lyrics…"
        case .found(.wordSynced, let source): return "Word by word · \(Self.shortName(source))"
        case .found(.lineSynced, let source): return "Line by line · \(Self.shortName(source))"
        case .found(.unsynced, _): return "Only unsynced lyrics found"
        case .found(.instrumental, _): return "Instrumental"
        case .notFound: return "No lyrics found"
        case .unavailable: return "Lyrics services unreachable"
        }
    }

    private static func shortName(_ source: String) -> String {
        source == LyricsProviderID.netease.displayName ? "NetEase" : source
    }

    // MARK: - Builders

    private func toggle(_ title: String, symbol: String, _ keyPath: ReferenceWritableKeyPath<Settings, Bool>) -> NSMenuItem {
        ActionItem(title, symbol: symbol, checked: settings[keyPath: keyPath]) { [weak self] in
            guard let self else { return }
            self.settings[keyPath: keyPath].toggle()
        }
    }
}
