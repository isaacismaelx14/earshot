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
}
