import AVFoundation

enum AudioFileInfo {
    /// Number of audio frames in the file; 0 when the file is missing or was never written to.
    static func frameCount(_ url: URL) throws -> Int64 {
        guard FileManager.default.fileExists(atPath: url.path) else { return 0 }
        return try AVAudioFile(forReading: url).length
    }

    /// True when no sample ever gets louder than `thresholdDB` (e.g. a muted or wrong microphone).
    /// Whisper invents phrases like "Thank you." on silence, so silent tracks are skipped entirely.
    static func isSilent(_ url: URL, thresholdDB: Float = -60) throws -> Bool {
        let file = try AVAudioFile(forReading: url)
        let threshold = powf(10, thresholdDB / 20)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1 << 16) else {
            return false
        }
        while file.framePosition < file.length {
            try file.read(into: buffer)
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            for channel in 0..<Int(buffer.format.channelCount) {
                let samples = channels[channel]
                for i in 0..<Int(buffer.frameLength) where abs(samples[i]) > threshold {
                    return false
                }
            }
        }
        return true
    }

    /// RMS level in dB of the audio between two times, over every channel. `-infinity` for
    /// digital silence, `nil` when the span holds no audio.
    static func levelDB(_ url: URL, from start: Double, to end: Double) throws -> Float? {
        let file = try AVAudioFile(forReading: url)
        let rate = file.processingFormat.sampleRate
        let first = max(0, AVAudioFramePosition(start * rate))
        let last = min(file.length, AVAudioFramePosition(end * rate))
        guard last > first else { return nil }

        file.framePosition = first
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1 << 16) else {
            return nil
        }
        var sum = 0.0
        var count = 0
        while file.framePosition < last {
            let frames = AVAudioFrameCount(min(Int64(buffer.frameCapacity), last - file.framePosition))
            try file.read(into: buffer, frameCount: frames)
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            for channel in 0..<Int(buffer.format.channelCount) {
                let samples = channels[channel]
                for i in 0..<Int(buffer.frameLength) { sum += Double(samples[i] * samples[i]) }
                count += Int(buffer.frameLength)
            }
        }
        guard count > 0 else { return nil }
        return Float(10 * log10(sum / Double(count)))
    }
}
