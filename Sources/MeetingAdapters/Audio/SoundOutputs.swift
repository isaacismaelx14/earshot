import AppKit
import CoreAudio
import Foundation
import MeetingCore

/// Where the sound of the apps that are playing right now actually goes.
public enum SoundOutputs {
    /// Apps producing sound at this moment (not Meet itself) and the devices they play on.
    public static func playingApps() -> [AppOutput] {
        let own = getpid()
        return processObjects().compactMap { process in
            guard let pid = value(process, kAudioProcessPropertyPID, pid_t(0)), pid != own,
                  value(process, kAudioProcessPropertyIsRunningOutput, UInt32(0)) == 1 else { return nil }
            let devices = objectIDs(process, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeOutput)
                .map(destination)
            return AppOutput(app: appName(process, pid: pid), destinations: devices)
        }
    }

    /// The Mac's own speakers, unless the headphone jack is in use (then there are none).
    static func builtInSpeakers() -> AudioDeviceID? {
        allDevices().first(where: isBuiltInSpeakers)
    }

    static func defaultOutputIsBuiltInSpeakers() -> Bool {
        guard let output = value(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0))
        else { return false }
        return isBuiltInSpeakers(output)
    }

    private static func isBuiltInSpeakers(_ device: AudioDeviceID) -> Bool {
        guard value(device, kAudioDevicePropertyTransportType, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn,
              hasOutput(device) else { return false }
        // Older Macs report the headphone jack as a data source of the same built-in device.
        let headphones: UInt32 = 0x6864_706E  // 'hdpn'
        return value(device, kAudioDevicePropertyDataSource, UInt32(0), scope: kAudioDevicePropertyScopeOutput) != headphones
    }

    private static func destination(_ device: AudioDeviceID) -> OutputDestination {
        OutputDestination(name: name(of: device) ?? "device \(device)", isBuiltInSpeakers: isBuiltInSpeakers(device))
    }

    private static func appName(_ process: AudioObjectID, pid: pid_t) -> String {
        if let name = NSRunningApplication(processIdentifier: pid)?.localizedName { return name }
        var address = address(kAudioProcessPropertyBundleID)
        var bundle: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        if AudioObjectGetPropertyData(process, &address, 0, nil, &size, &bundle) == noErr, let bundle {
            return bundle.takeRetainedValue() as String
        }
        return "pid \(pid)"
    }

    private static func name(of device: AudioDeviceID) -> String? {
        var address = address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr, let name else { return nil }
        return name.takeRetainedValue() as String
    }

    private static func processObjects() -> [AudioObjectID] {
        objectIDs(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList)
    }

    private static func allDevices() -> [AudioDeviceID] {
        objectIDs(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices)
    }

    private static func hasOutput(_ device: AudioDeviceID) -> Bool {
        var address = address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func address(
        _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func objectIDs(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> [AudioObjectID] {
        var address = address(selector, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func value<T: FixedWidthInteger>(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> T? {
        var address = address(selector, scope: scope)
        var result = initial
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &result) == noErr ? result : nil
    }
}
