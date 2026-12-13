import AVFoundation
import AppKit
import SwiftUI

/// Tuning for playing a moving cover.
enum CoverFilmConfig {
    /// Seconds it takes to come up over the still cover. Sane range: 0.3–2.
    static let fadeIn: TimeInterval = 0.8
    /// Seconds without a new frame of the poster (the song paused, the overlay hidden) before the
    /// film pauses too. Sane range: 0.3–2.
    static let idle: TimeInterval = 0.6
}

/// The album's moving cover, looping silently, its sides melting away like the still cover's. It
/// comes up once its first frame is ready, and runs only while the poster does.
struct CoverFilm: NSViewRepresentable {
    var file: URL
    /// The poster's time: the film plays while this moves.
    var time: TimeInterval
    /// How much of each side fades out, 0–0.5.
    var sideFade: CGFloat
    /// Called once it covers the still cover.
    var onCovering: () -> Void

    /// Whether covers may move now: wanted, and not saving power or holding still.
    @MainActor
    static func allowed(_ settings: Settings) -> Bool {
        settings.motionCovers && !settings.saveEnergy && !ProcessInfo.processInfo.isLowPowerModeEnabled
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func makeNSView(context: Context) -> CoverFilmView { CoverFilmView(file: file, onCovering: onCovering) }
    func updateNSView(_ view: CoverFilmView, context: Context) { view.show(time: time, sideFade: sideFade) }
    static func dismantleNSView(_ view: CoverFilmView, coordinator: ()) { view.stop() }
}

@MainActor
final class CoverFilmView: NSView {
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private let film: AVPlayerLayer
    private let sides = CAGradientLayer()
    private var ready: NSKeyValueObservation?
    private var onCovering: (() -> Void)?
    private var lastTime: TimeInterval?
    private var idleTimer: Timer?

    init(file: URL, onCovering: @escaping () -> Void) {
        film = AVPlayerLayer(player: player)
        self.onCovering = onCovering
        super.init(frame: .zero)
        wantsLayer = true
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: file))
        film.videoGravity = .resizeAspectFill
        film.opacity = 0
        sides.startPoint = CGPoint(x: 0, y: 0.5)
        sides.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.addSublayer(film)
        layer?.mask = sides
        ready = film.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.comeUp() } }
        }
    }

    required init?(coder: NSCoder) { fatalError("CoverFilmView does not support NSCoder") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        withoutAnimation {
            film.frame = bounds
            sides.frame = bounds
        }
    }

    /// Called for every frame the poster draws.
    func show(time: TimeInterval, sideFade: CGFloat) {
        if sides.locations == nil || abs((sides.locations?[2].doubleValue ?? 0) - sideFade) > 0.001 {
            withoutAnimation {
                let clear = CGColor(gray: 0, alpha: 0), half = CGColor(gray: 0, alpha: 0.5), full = CGColor(gray: 0, alpha: 1)
                sides.colors = sideFade > 0 ? [clear, half, full, full, half, clear] : [full, full, full, full, full, full]
                sides.locations = [0, sideFade / 2, sideFade, 1 - sideFade, 1 - sideFade / 2, 1].map { NSNumber(value: Double($0)) }
            }
        }
        defer { lastTime = time }
        // One frame of a paused song isn't playing.
        guard let lastTime, lastTime != time else { return }
        if player.rate == 0 { player.play() }
        if let idleTimer, idleTimer.isValid {
            idleTimer.fireDate = Date(timeIntervalSinceNow: CoverFilmConfig.idle)
        } else {
            idleTimer = Timer.scheduledTimer(withTimeInterval: CoverFilmConfig.idle, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.player.pause() }
            }
        }
    }

    var isPlaying: Bool { player.rate != 0 }
    /// Times round so far.
    var loops: Int { looper?.loopCount ?? 0 }

    func stop() {
        idleTimer?.invalidate()
        ready = nil
        onCovering = nil
        looper?.disableLooping()
        player.pause()
        player.removeAllItems()
    }

    private func comeUp() {
        guard film.opacity == 0, let done = onCovering else { return }
        onCovering = nil
        CATransaction.begin()
        CATransaction.setAnimationDuration(CoverFilmConfig.fadeIn)
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { done() } }
        film.opacity = 1
        CATransaction.commit()
    }

    private func withoutAnimation(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }
}
