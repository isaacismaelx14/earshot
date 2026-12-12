import CoreAudio
import Foundation
import MeetingCore

public struct AudioInputDevice: Identifiable, Hashable, Sendable {
    public let id: String  // Device UID: stable across reboots and reconnections.
    public let name: String
    let deviceID: AudioDeviceID
}

/// Lists the Mac's audio input devices (built-in mic, AirPods, USB mics…).
public enum AudioInputDevices {
    public static func all() -> [AudioInputDevice] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }

        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }

        return ids.compactMap { id in
            guard hasInput(id), let uid = string(id, kAudioDevicePropertyDeviceUID),
                  let name = string(id, kAudioObjectPropertyName) else { return nil }
            return AudioInputDevice(id: uid, name: name, deviceID: id)
        }
    }

    static func device(withUID uid: String) -> AudioInputDevice? {
        all().first { $0.id == uid }
    }

    /// The Mac's own microphone, if it has one.
    public static func builtIn() -> AudioInputDevice? {
        all().first { uint32($0.deviceID, kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeBuiltIn }
    }

    /// Whether the sound of the apps playing right now comes out of the Mac's own speakers (not
    /// headphones or a display). Apps pick their own output, so this looks at each playing app and
    /// only falls back to the system default output when nothing is playing.
    public static func playsOnBuiltInSpeakers() -> Bool {
        SoundRouting.playsOnBuiltInSpeakers(
            apps: SoundOutputs.playingApps(),
            defaultOutputIsBuiltInSpeakers: SoundOutputs.defaultOutputIsBuiltInSpeakers()
        )
    }

    private static func uint32(
        _ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func hasInput(_ id: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr,
              let value else { return nil }
        return value.takeRetainedValue() as String
    }
}
