import AVFoundation
import os

/// Keeps the app running in the background so the lock-screen card can move on line by line:
/// iPadOS suspends an app soon after it leaves the screen unless it's playing audio, so this plays
/// silence, mixed with whatever else is playing so Music carries on undisturbed.
///
/// Fine for an app you install yourself; the App Store wouldn't take it.
@MainActor
final class KeepAlive {
    private let logger = Logger(subsystem: "com.openlyrics.ios", category: "KeepAlive")
    private var engine: AVAudioEngine?
    private var observers: [NSObjectProtocol] = []

    var isRunning: Bool { engine?.isRunning == true }

    func start() {
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let engine = AVAudioEngine()
            let format = engine.outputNode.inputFormat(forBus: 0)
            let silence = Self.silentSource()
            engine.attach(silence)
            engine.connect(silence, to: engine.mainMixerNode, format: format)
            try engine.start()
            self.engine = engine
            logger.info("Running in the background")
        } catch {
            logger.error("Couldn't keep running in the background: \(error.localizedDescription, privacy: .public)")
        }
        guard observers.isEmpty else { return }
        // A call or another app's audio stops the engine; start it again when it's over.
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            let ended = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.ended.rawValue
            MainActor.assumeIsolated {
                guard ended, let self, self.engine != nil else { return }
                self.restart()
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.engine != nil else { return }
                self.restart()
            }
        })
    }

    func stop() {
        guard let engine else { return }
        engine.stop()
        self.engine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        logger.info("Stopped running in the background")
    }

    private func restart() {
        engine?.stop()
        engine = nil
        start()
    }

    /// A source that renders zeros. Built outside the main actor: its block runs on the audio thread.
    private nonisolated static func silentSource() -> AVAudioSourceNode {
        AVAudioSourceNode { _, _, _, audioBufferList in
            for buffer in UnsafeMutableAudioBufferListPointer(audioBufferList) {
                if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
            }
            return noErr
        }
    }
}
