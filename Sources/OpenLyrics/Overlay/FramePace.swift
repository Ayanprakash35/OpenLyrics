import SwiftUI

/// Frame pacing tuning.
enum FramePaceConfig {
    /// Frames a second while words move: the stack's spring, the lens rolling, icons popping in.
    static let fast: Double = 60
    /// Frames a second otherwise: the box fill sweeping and the slow drift. 20 divides the
    /// display's 60 and 120 Hz, so frames stay evenly spaced.
    static let calm: Double = 20
    /// The same with Save Energy on: half the frames, about a third less CPU.
    static let energySavingFast: Double = 30
    static let energySavingCalm: Double = 15
    /// Seconds after a word starts that motion stays fast. Covers the longest transition (the
    /// stack's 0.34 s spring and the icons' 0.38 s pop) with a little to spare.
    static let fastWindow: TimeInterval = 0.4
}

/// When the overlay should draw quickly. The view sets the next fast window each frame from the
/// lyrics' timing; the schedule reads it as it picks each following frame. Shared between the
/// main actor (writer) and SwiftUI's timeline (reader), hence the lock.
final class FramePace: @unchecked Sendable {
    private let lock = NSLock()
    private var fastFrom = Date.distantFuture
    private var fastUntil = Date.distantPast
    private var fastRate = FramePaceConfig.fast
    private var calmRate = FramePaceConfig.calm

    /// Halves the frame rates (Save Energy), or restores them.
    func setSavingEnergy(_ saving: Bool) {
        lock.withLock {
            fastRate = saving ? FramePaceConfig.energySavingFast : FramePaceConfig.fast
            calmRate = saving ? FramePaceConfig.energySavingCalm : FramePaceConfig.calm
        }
    }

    func setFastWindow(from: Date, until: Date) {
        lock.withLock {
            fastFrom = from
            fastUntil = until
        }
    }

    func interval(after date: Date) -> TimeInterval {
        lock.withLock {
            // A frame landing just short of the window starts fast pacing in time for it.
            let fast = date >= fastFrom.addingTimeInterval(-1 / calmRate) && date <= fastUntil
            return 1 / (fast ? fastRate : calmRate)
        }
    }

    /// The fast window around `time` (song seconds) for words starting at `starts`: the one in
    /// progress, or else the next one. Motion begins `lead` before a word and lasts `length` after it
    /// starts. In song seconds; nil when no word starts ahead.
    static func window(starts: [TimeInterval], at time: TimeInterval, length: TimeInterval = FramePaceConfig.fastWindow,
                       lead: TimeInterval = 0) -> (from: TimeInterval, until: TimeInterval)? {
        var low = 0, high = starts.count - 1, last = -1
        while low <= high {
            let middle = (low + high) / 2
            if starts[middle] - lead <= time { last = middle; low = middle + 1 } else { high = middle - 1 }
        }
        if last >= 0, time - starts[last] < length {
            // Back-to-back words chain into one window.
            var until = starts[last] + length
            var next = last + 1
            while next < starts.count, starts[next] - lead <= until {
                until = starts[next] + length
                next += 1
            }
            return (time, until)
        }
        guard last + 1 < starts.count else { return nil }
        let next = starts[last + 1]
        return (next - lead, next + length)
    }
}

/// Seconds a poster's page has been moving: it runs on from one song to the next, where the song's
/// own time jumps, and stands still with a paused song.
@MainActor
final class PageClock {
    private(set) var time: TimeInterval = 0
    private var last: TimeInterval?

    func advance(to now: TimeInterval, isRunning: Bool) -> TimeInterval {
        if let last, isRunning { time += min(max(now - last, 0), 0.2) }
        last = isRunning ? now : nil
        return time
    }
}

/// A timeline whose frames come at `FramePace`'s current rate.
struct PacedSchedule: TimelineSchedule {
    let pace: FramePace
    /// False draws one still frame.
    var isRunning = true

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        let pace = self.pace
        guard isRunning else { return AnySequence([startDate]) }
        return AnySequence(sequence(first: startDate) { date in
            date.addingTimeInterval(mode == .lowFrequency ? 1 : pace.interval(after: date))
        })
    }
}
