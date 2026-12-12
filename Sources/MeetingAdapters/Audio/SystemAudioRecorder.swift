import AVFoundation
import AudioToolbox
import CoreAudio
import MeetingCore

public enum SystemAudioError: Error, CustomStringConvertible {
    case coreAudio(String, OSStatus)
    case unsupportedFormat

    public var description: String {
        switch self {
        case .coreAudio(let step, let status): "Core Audio failed to \(step) (OSStatus \(status))"
        case .unsupportedFormat: "System audio tap reported an unsupported format"
        }
    }
}

/// Records everything the Mac plays (Zoom, Meet, Teams…) through a Core Audio process tap.
///
/// Requires macOS 14.2+. The first run triggers the "System Audio Recording" permission prompt.
/// Pipeline: process tap → private aggregate device → IOProc → WAV file.
public final class SystemAudioRecorder: AudioRecorder {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var writer: AudioFileWriter?
    private let queue = DispatchQueue(label: "meeting-transcriber.system-audio", qos: .userInitiated)

    /// What the tap delivered during the last recording.
    public private(set) var stats: CaptureStats?
    private let feed: LiveAudioFeed?

    private let forwardsAudio: Bool

    /// Where the captured audio goes to be played back, when `forwardsAudio` is on.
    private(set) var forwarded: (buffer: AudioRingBuffer, sampleRate: Double)?

    /// Longest delay forwarded audio may build up before the oldest is dropped.
    static let maxForwardingDelay: Double = 0.12

    /// - Parameters:
    ///   - forwardsAudio: silences what other apps play and hands it to `forwarded` instead, so
    ///     Meet can play it itself (which lets the microphone cancel it as echo).
    ///   - onSamples: receives 16 kHz mono audio as it is captured, for live transcription.
    public init(forwardsAudio: Bool = false, onSamples: (@Sendable ([Float]) -> Void)? = nil) {
        self.forwardsAudio = forwardsAudio
        feed = onSamples.map(LiveAudioFeed.init)
    }

    public func start(writingTo url: URL) throws {
        // Our own playback of the meeting must not be recorded again (or silenced).
        let ownProcess = forwardsAudio ? try Self.processObject(of: getpid()) : nil
        let tapDescription = CATapDescription(stereoGlobalTapButExcludeProcesses: ownProcess.map { [$0] } ?? [])
        tapDescription.uuid = UUID()
        tapDescription.isPrivate = true
        // While tapped, other apps are silent: Meet plays their audio instead. macOS unmutes them
        // as soon as the tap is gone, including if Meet quits or crashes.
        tapDescription.muteBehavior = forwardsAudio ? .mutedWhenTapped : .unmuted

        try check("create process tap", AudioHardwareCreateProcessTap(tapDescription, &tapID))

        // The aggregate device delivers each stream as one interleaved Float32 buffer,
        // whatever layout the tap itself reports, so the file is written interleaved.
        let tap = try tapFormat()
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: tap.mSampleRate,
            channels: AVAudioChannelCount(tap.mChannelsPerFrame),
            interleaved: true
        ) else {
            throw SystemAudioError.unsupportedFormat
        }

        let outputUID = try defaultOutputDeviceUID()
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "MeetingTranscriber Tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: tapDescription.uuid.uuidString,
            ]],
        ]
        try check(
            "create aggregate device",
            AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID)
        )

        let writer = try AudioFileWriter(url: url, format: format)
        self.writer = writer

        let stats = CaptureStats()
        self.stats = stats
        let feed = self.feed
        let ring = forwardsAudio
            ? AudioRingBuffer(channels: Int(format.channelCount), capacity: Int(format.sampleRate * Self.maxForwardingDelay))
            : nil
        forwarded = ring.map { ($0, format.sampleRate) }

        try check("create IO proc", AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) {
            _, inputData, _, _, _ in
            let list = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inputData))
            guard let buffer = Self.tapBuffer(from: list, format: format) else {
                stats.record(list, framesWritten: nil)
                return
            }
            writer.write(buffer)
            if let ring, let samples = buffer.floatChannelData {
                ring.write(interleaved: UnsafeBufferPointer(start: samples[0], count: Int(buffer.frameLength) * Int(format.channelCount)))
            }
            feed?.handle(buffer)
            stats.record(list, framesWritten: Int64(buffer.frameLength))
        })
        try check("start device", AudioDeviceStart(aggregateID, procID))
    }

    public func stop() {
        if let procID {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
            self.procID = nil
        }
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
        writer?.finish()
        writer = nil
        forwarded = nil
    }

    deinit { stop() }

    /// Copies the tap's stream out of the aggregate device's input.
    ///
    /// The aggregate lists the output sub-device's own input streams first and the tap's stream
    /// last, so the last buffer is the system audio.
    static func tapBuffer(from list: UnsafeMutableAudioBufferListPointer, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let source = list.last,
              let data = source.mData,
              source.mNumberChannels == format.channelCount,
              source.mDataByteSize > 0 else { return nil }

        let bytesPerFrame = UInt32(MemoryLayout<Float>.size) * source.mNumberChannels
        let frames = source.mDataByteSize / bytesPerFrame
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let destination = buffer.audioBufferList.pointee.mBuffers.mData else { return nil }

        memcpy(destination, data, Int(frames * bytesPerFrame))
        buffer.frameLength = frames
        return buffer
    }

    /// Core Audio's object for a process; it exists once the process has talked to the audio system.
    static func processObject(of pid: pid_t) throws -> AudioObjectID {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pid = pid
        var object = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address,
            UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object
        )
        guard status == noErr, object != kAudioObjectUnknown else {
            throw SystemAudioError.coreAudio("find this app's audio process", status == noErr ? -1 : status)
        }
        return object
    }

    private func tapFormat() throws -> AudioStreamBasicDescription {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var description = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check("read tap format", AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &description))
        return description
    }

    private func defaultOutputDeviceUID() throws -> String {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(
            "read default output device",
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        )

        address.mSelector = kAudioDevicePropertyDeviceUID
        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        try check("read output device UID", AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &uid))
        guard let uid else { throw SystemAudioError.coreAudio("read output device UID", -1) }
        return uid.takeRetainedValue() as String
    }

    private func check(_ step: String, _ status: OSStatus) throws {
        guard status == noErr else { throw SystemAudioError.coreAudio(step, status) }
    }
}
