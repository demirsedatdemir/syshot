import CoreAudio

/// The default sound output device, as far as monitor volume is concerned.
enum AudioOutput {
    struct Device {
        let name: String
        /// Whether macOS can set its volume itself. Monitors on DisplayPort
        /// or HDMI cannot: their volume lives in the monitor.
        let hasVolumeControl: Bool
    }

    static func current() -> Device? {
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown,
              let name = name(of: device) else { return nil }
        return Device(name: name, hasVolumeControl: hasVolumeControl(device))
    }

    private static func name(of device: AudioDeviceID) -> String? {
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let status = withUnsafeMutablePointer(to: &name) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0)
        }
        guard status == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    /// True if the volume can be set on the main element or on either of the
    /// first two channels.
    private static func hasVolumeControl(_ device: AudioDeviceID) -> Bool {
        [kAudioObjectPropertyElementMain, 1, 2].contains { element in
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element)
            var settable: DarwinBoolean = false
            return AudioObjectHasProperty(device, &address)
                && AudioObjectIsPropertySettable(device, &address, &settable) == noErr
                && settable.boolValue
        }
    }
}
