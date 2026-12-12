import AVFoundation
import AudioToolbox
import MeetingCore

public enum MicrophoneError: Error, CustomStringConvertible {
    case cannotSelectDevice(String, OSStatus)

    public var description: String {
        switch self {
        case .cannotSelectDevice(let name, let status): "Could not use microphone \(name) (OSStatus \(status))"
        }
    }
}

/// Records one input device (system default unless a device UID is given) to a file.
public final class MicrophoneRecorder: AudioRecorder {
    private let engine = AVAudioEngine()
    private let deviceUID: String?
    private let feed: LiveAudioFeed?
    private var writer: AudioFileWriter?
    private var player: AVAudioSourceNode?

    /// Meeting audio to play while recording. Playing it from this engine is what lets macOS's
    /// voice processing cancel it from the microphone. Set before `start`.
    var playback: (buffer: AudioRingBuffer, sampleRate: Double)?

    /// - Parameter onSamples: receives 16 kHz mono audio as it is captured, for live transcription.
    public init(deviceUID: String? = nil, onSamples: (@Sendable ([Float]) -> Void)? = nil) {
        self.deviceUID = deviceUID
        self.feed = onSamples.map(LiveAudioFeed.init)
    }

    public static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    public func start(writingTo url: URL) throws {
        let input = engine.inputNode
        let device = deviceUID.flatMap(AudioInputDevices.device(withUID:))
        if let device { try select(device.deviceID, named: device.name, on: input) }

        if let playback {
            try input.setVoiceProcessingEnabled(true)
            // Other apps are already silenced by the tap; don't duck our own playback either.
            input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
            // Voice processing swaps in a unit that does input AND output: element 0 is the output,
            // element 1 the input. The output is pinned to the Mac's speakers (the echo canceller
            // only works with them) instead of wherever the default output happens to be; putting
            // the microphone on element 0 would send the meeting to its own headphone jack.
            if let device { try select(device.deviceID, named: device.name, on: input, element: 1) }
            if let speakers = SoundOutputs.builtInSpeakers() {
                try select(speakers, named: "the Mac's speakers", on: input, element: 0)
            }
            attachPlayer(playback)
        }

        // Read the format after choosing the device: each device has its own sample rate and channels.
        let format = input.outputFormat(forBus: 0)
        // Voice processing reports one channel per output channel (10 on some setups), all
        // carrying the same cleaned-up voice: keep just one.
        let mono = playback != nil && format.channelCount > 1
            ? AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1)
            : nil
        let writer = try AudioFileWriter(url: url, format: mono ?? format)
        self.writer = writer

        let feed = self.feed
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            let recorded = mono.flatMap { Self.firstChannel(of: buffer, as: $0) } ?? buffer
            writer.write(recorded)
            feed?.handle(recorded)
        }
        engine.prepare()
        try engine.start()
    }

    public func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        if let player {
            engine.detach(player)
            self.player = nil
            try? engine.inputNode.setVoiceProcessingEnabled(false)
        }
        writer?.finish()
        writer = nil
    }

    private func attachPlayer(_ playback: (buffer: AudioRingBuffer, sampleRate: Double)) {
        let ring = playback.buffer
        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: playback.sampleRate, channels: AVAudioChannelCount(ring.channels)
        ) else { return }
        let player = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            ring.read(into: buffers.compactMap { $0.mData?.assumingMemoryBound(to: Float.self) }, frames: Int(frameCount))
            return noErr
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        // With voice processing the output reports an odd multichannel layout that fails to
        // initialize (-10875) unless the mixer → output link gets a plain stereo format.
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: format)
        self.player = player
    }

    private static func firstChannel(of buffer: AVAudioPCMBuffer, as format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let source = buffer.floatChannelData,
              let mono = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
              let target = mono.floatChannelData else { return nil }
        mono.frameLength = buffer.frameLength
        target[0].update(from: source[0], count: Int(buffer.frameLength))
        return mono
    }

    private func select(_ device: AudioDeviceID, named name: String, on input: AVAudioInputNode, element: AudioUnitElement = 0) throws {
        guard let unit = input.audioUnit else { return }
        var deviceID = device
        var current = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        if AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, element, &current, &size) == noErr,
           current == deviceID { return }
        let status = AudioUnitSetProperty(
            unit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global,
            element,
            &deviceID,
            UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        guard status == noErr else { throw MicrophoneError.cannotSelectDevice(name, status) }
    }
}
