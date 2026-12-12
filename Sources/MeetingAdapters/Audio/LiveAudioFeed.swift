import AVFoundation

/// Converts one track's capture buffers to 16 kHz mono samples for live transcription.
///
/// Each track gets its own feed and is called from a single audio thread, so the converter
/// (which keeps resampling state between buffers) is never used concurrently.
public final class LiveAudioFeed: @unchecked Sendable {
    static let outputFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false
    )!

    private let deliver: @Sendable ([Float]) -> Void
    private var converter: AVAudioConverter?

    public init(deliver: @escaping @Sendable ([Float]) -> Void) {
        self.deliver = deliver
    }

    public func handle(_ buffer: AVAudioPCMBuffer) {
        guard buffer.frameLength > 0, let converter = converter(for: buffer.format) else { return }

        let ratio = Self.outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: Self.outputFormat, frameCapacity: capacity) else { return }

        var supplied = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if supplied {
                status.pointee = .noDataNow
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, output.frameLength > 0, let channel = output.floatChannelData?[0] else { return }
        deliver(Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength))))
    }

    private func converter(for format: AVAudioFormat) -> AVAudioConverter? {
        if let converter, converter.inputFormat == format { return converter }
        let created = AVAudioConverter(from: format, to: Self.outputFormat)
        created?.downmix = true  // Stereo meeting audio → mono, keeping both channels.
        converter = created
        return created
    }
}
