import AudioToolbox
import CoreAudio

/// Main volume of the current default output device (follows AirPods etc.,
/// because the device is looked up on every read).
public final class SystemVolume: LevelControl, @unchecked Sendable {
    public let name = "volume"
    private var device: AudioObjectID = 0

    public init() {}

    public func readLevel() -> Double? {
        guard let dev = Self.defaultOutputDevice() else { return nil }
        device = dev
        var address = Self.volumeAddress
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(dev, &address, 0, nil, &size, &volume) == noErr else { return nil }
        return isMuted(dev) ? 0 : Double(volume)
    }

    public func writeLevel(_ level: Double) {
        if device == 0, let dev = Self.defaultOutputDevice() { device = dev }
        guard device != 0 else { return }
        var address = Self.volumeAddress
        var volume = Float32(level)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &volume)
        setMuted(device, level == 0)
    }

    // MARK: - CoreAudio helpers

    private static var volumeAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                                   mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }
    private static var muteAddress: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                   mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    static func defaultOutputDevice() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var dev = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &dev)
        return status == noErr && dev != 0 ? dev : nil
    }

    private func isMuted(_ dev: AudioObjectID) -> Bool {
        var address = Self.muteAddress
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectHasProperty(dev, &address),
              AudioObjectGetPropertyData(dev, &address, 0, nil, &size, &muted) == noErr else { return false }
        return muted != 0
    }

    private func setMuted(_ dev: AudioObjectID, _ mute: Bool) {
        var address = Self.muteAddress
        guard AudioObjectHasProperty(dev, &address), isMuted(dev) != mute else { return }
        var value: UInt32 = mute ? 1 : 0
        AudioObjectSetPropertyData(dev, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }
}
