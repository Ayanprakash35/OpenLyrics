import ActivityKit
import Foundation
import os

/// Starts, updates and ends the lock-screen card. One card lasts across songs: iPadOS only lets
/// an app start a Live Activity while it's on screen, but it can update one from the background.
@MainActor
final class LyricsActivityController {
    private let logger = Logger(subsystem: "com.openlyrics.ios", category: "LiveActivity")
    private var activity: Activity<LyricsActivityAttributes>?

    var isRunning: Bool {
        guard let activity else { return false }
        return activity.activityState == .active || activity.activityState == .stale
    }

    /// Whether Live Activities are allowed (Settings › OpenLyrics › Live Activities).
    var isAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Starts the card if it isn't showing. Only works while the app is on screen.
    func start(with state: LyricsActivityAttributes.ContentState) {
        guard !isRunning, isAllowed else { return }
        // A card left over from before the app was last closed can't be updated reliably; replace it.
        for old in Activity<LyricsActivityAttributes>.activities {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
        do {
            activity = try Activity.request(
                attributes: LyricsActivityAttributes(),
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
            logger.info("Lock-screen card started")
        } catch {
            logger.error("Couldn't start the lock-screen card: \(error.localizedDescription, privacy: .public)")
        }
    }

    func update(_ state: LyricsActivityAttributes.ContentState, staleAfter: Date? = nil) {
        guard let activity, isRunning else { return }
        let content = ActivityContent(state: state, staleDate: staleAfter)
        Task { await activity.update(content) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
        logger.info("Lock-screen card ended")
    }
}
