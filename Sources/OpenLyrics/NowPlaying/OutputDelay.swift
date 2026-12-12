import CoreAudio
import Foundation
import os

/// How late the sound reaches your ears after the player plays it: the current output device's
/// latency as Core Audio reports it. Small for the built-in speakers, around a fifth of a second
/// for Bluetooth headphones, seconds for AirPlay. The lyrics wait that long so they land with what
/// you hear. Kept current as the output device changes.
@MainActor
final class OutputDelay: ObservableObject {
    static let shared = OutputDelay()

    private let logger = Logger(subsystem: "com.openlyrics.app", category: "OutputDelay")
    /// Seconds.
    @Published private(set) var seconds: TimeInterval = 0
    @Published private(set) var deviceName = ""
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var watching = false

    private init() {
        refresh()
        watchDefaultDevice()
    }

    /// Re-reads the default output device and its latency.
    func refresh() {
        let current = Self.defaultOutputDevice()
        if current != device {
            device = current
            watchLatency(of: current)
        }
        let latency = Self.latency(of: current)
        let name = Self.name(of: current)
        if abs(latency - seconds) > 0.001 || name != deviceName {
            seconds = latency
            deviceName = name
            logger.info("Output: \(name, privacy: .public), \(String(format: "%.0f", latency * 1000), privacy: .public) ms")
        }
    }

    private func watchDefaultDevice() {
        guard !watching else { return }
        watching = true
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { _, _ in
            MainActor.assumeIsolated { OutputDelay.shared.refresh() }
        }
    }

    private func watchLatency(of device: AudioObjectID) {
        guard device != kAudioObjectUnknown else { return }
        for selector in [kAudioDevicePropertyLatency, kAudioDevicePropertySafetyOffset, kAudioDevicePropertyBufferFrameSize] {
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeWildcard,
                                                     mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(device, &address, .main) { _, _ in
                MainActor.assumeIsolated { OutputDelay.shared.refresh() }
            }
        }
    }

    // MARK: - Core Audio

    private static func property<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                    _ scope: AudioObjectPropertyScope, default value: T) -> T {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var result = value
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &result) == noErr ? result : value
    }

    static func defaultOutputDevice() -> AudioObjectID {
        property(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice,
                 kAudioObjectPropertyScopeGlobal, default: AudioObjectID(kAudioObjectUnknown))
    }

    /// Device, stream and safety latency plus one buffer, in seconds.
    static func latency(of device: AudioObjectID) -> TimeInterval {
        guard device != kAudioObjectUnknown else { return 0 }
        let rate = property(device, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, default: Float64(0))
        guard rate > 0 else { return 0 }
        let frames = property(device, kAudioDevicePropertyLatency, kAudioObjectPropertyScopeOutput, default: UInt32(0))
            + property(device, kAudioDevicePropertySafetyOffset, kAudioObjectPropertyScopeOutput, default: UInt32(0))
            + property(device, kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal, default: UInt32(0))
            + streamLatency(of: device)
        // Anything past a few seconds is a misreport, not a delay to wait out.
        return min(Double(frames) / rate, 3)
    }

    private static func streamLatency(of device: AudioObjectID) -> UInt32 {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioObjectPropertyScopeOutput,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size >= 4 else { return 0 }
        var streams = [AudioStreamID](repeating: 0, count: Int(size) / MemoryLayout<AudioStreamID>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &streams) == noErr, let first = streams.first else { return 0 }
        return property(first, kAudioStreamPropertyLatency, kAudioObjectPropertyScopeGlobal, default: UInt32(0))
    }

    static func name(of device: AudioObjectID) -> String {
        guard device != kAudioObjectUnknown else { return "" }
        var address = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr, let name else { return "" }
        return name.takeRetainedValue() as String
    }
}
