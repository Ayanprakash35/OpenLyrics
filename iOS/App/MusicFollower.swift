import MediaPlayer
import UIKit

/// The playback types the shared `PlaybackClock` works with (on the Mac they come with its
/// AppleScript player monitor).
enum NowPlayingMonitor {
    enum PlaybackState: Sendable {
        case playing, paused, stopped
    }

    struct PositionSample: Equatable, Sendable {
        var state: PlaybackState
        var trackID: String
        var position: TimeInterval
        var duration: TimeInterval?
        var measuredAt: TimeInterval = 0
    }
}

/// Follows what the Music app is playing: the song, and — once a second, and whenever Music says
/// something changed — where it is in it.
@MainActor
final class MusicFollower {
    struct Track: Equatable, Sendable {
        var id: String
        var title: String
        var artist: String
        var album: String
        var duration: TimeInterval?
    }

    enum Access: Equatable {
        case undetermined, granted, denied
    }

    /// Seconds between position checks. Sane range: 0.5–2.
    static let pollInterval: TimeInterval = 1

    var onTrack: ((Track?) -> Void)?
    var onSample: ((NowPlayingMonitor.PositionSample) -> Void)?

    private let player = MPMusicPlayerController.systemMusicPlayer
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var track: Track?
    private var lastPosition: (position: TimeInterval, uptime: TimeInterval)?

    var access: Access {
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized: .granted
        case .notDetermined: .undetermined
        default: .denied
        }
    }

    func requestAccess() async -> Access {
        guard access == .undetermined else { return access }
        await withCheckedContinuation { continuation in
            MPMediaLibrary.requestAuthorization { _ in continuation.resume() }
        }
        return access
    }

    func start() {
        guard timer == nil else { return }
        player.beginGeneratingPlaybackNotifications()
        for name in [Notification.Name.MPMusicPlayerControllerNowPlayingItemDidChange, .MPMusicPlayerControllerPlaybackStateDidChange] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: player, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            })
        }
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        poll()
    }

    func poll() {
        let item = player.nowPlayingItem
        let current = item.map(Self.track(from:))
        if current != track {
            track = current
            lastPosition = nil
            onTrack?(current)
        }
        guard let current else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let position = player.currentPlaybackTime.isFinite ? player.currentPlaybackTime : 0
        onSample?(NowPlayingMonitor.PositionSample(
            state: state(position: position, at: now), trackID: current.id, position: position,
            duration: current.duration, measuredAt: now
        ))
        lastPosition = (position, now)
    }

    /// The cover as image data, when Music has it (streamed songs often don't).
    func artworkData() -> Data? {
        player.nowPlayingItem?.artwork?.image(at: CGSize(width: 600, height: 600))?.pngData()
    }

    /// Music's playback state can lag or stick after the app has been in the background, so a
    /// position that moves on in step with the clock counts as playing too.
    private func state(position: TimeInterval, at now: TimeInterval) -> NowPlayingMonitor.PlaybackState {
        switch player.playbackState {
        case .playing, .seekingForward, .seekingBackward: return .playing
        case .stopped: return .stopped
        default:
            guard let last = lastPosition else { return .paused }
            let elapsed = now - last.uptime, moved = position - last.position
            return elapsed > 0.3 && abs(moved - elapsed) < 0.35 ? .playing : .paused
        }
    }

    private static func track(from item: MPMediaItem) -> Track {
        let id = item.playbackStoreID.isEmpty || item.playbackStoreID == "0"
            ? (item.persistentID != 0 ? String(item.persistentID) : "\(item.title ?? "")|\(item.artist ?? "")")
            : item.playbackStoreID
        return Track(
            id: id,
            title: item.title ?? "",
            artist: item.artist ?? "",
            album: item.albumTitle ?? "",
            duration: item.playbackDuration > 0 ? item.playbackDuration : nil
        )
    }
}
