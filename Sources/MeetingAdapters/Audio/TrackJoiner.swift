import AVFoundation

/// Joins two recordings of the same track (e.g. a meeting that was cut and resumed) into one file.
enum TrackJoiner {
    enum JoinError: Error {
        case conversionUnavailable
    }

    private static let chunk: AVAudioFrameCount = 1 << 16

    /// Rewrites `earlier` as: its own audio, silence up to `offset` seconds, then `later`
    /// (converted to `earlier`'s sample rate and channels when they differ).
    static func append(_ later: URL, to earlier: URL, startingAt offset: Double) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: later.path), let laterFile = try? AVAudioFile(forReading: later), laterFile.length > 0 else {
            return
        }
        let earlierFile = fm.fileExists(atPath: earlier.path) ? try? AVAudioFile(forReading: earlier) : nil
        let template = earlierFile ?? laterFile

        let joined = earlier.deletingLastPathComponent()
            .appendingPathComponent(".joining-\(UUID().uuidString).wav")
        do {
            var output: AVAudioFile? = try AVAudioFile(
                forWriting: joined, settings: template.fileFormat.settings,
                commonFormat: .pcmFormatFloat32, interleaved: false
            )
            let writer = output!
            let format = writer.processingFormat

            if let earlierFile { try copy(earlierFile, to: writer) }

            let paddingFrames = AVAudioFramePosition(offset * format.sampleRate) - writer.length
            if paddingFrames > 0 { try writeSilence(AVAudioFrameCount(paddingFrames), to: writer) }

            if laterFile.processingFormat.sampleRate == format.sampleRate,
               laterFile.processingFormat.channelCount == format.channelCount {
                try copy(laterFile, to: writer)
            } else {
                try convert(laterFile, to: writer)
            }

            if #available(macOS 15.0, *) { writer.close() }
            output = nil
            _ = output
        } catch {
            try? fm.removeItem(at: joined)
            throw error
        }

        if fm.fileExists(atPath: earlier.path) {
            _ = try fm.replaceItemAt(earlier, withItemAt: joined)
        } else {
            try fm.moveItem(at: joined, to: earlier)
        }
    }

    private static func copy(_ source: AVAudioFile, to destination: AVAudioFile) throws {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: chunk) else { return }
        source.framePosition = 0
        while source.framePosition < source.length {
            try source.read(into: buffer)
            guard buffer.frameLength > 0 else { break }
            try destination.write(from: buffer)
        }
    }

    private static func writeSilence(_ frames: AVAudioFrameCount, to destination: AVAudioFile) throws {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: destination.processingFormat, frameCapacity: chunk) else { return }
        var remaining = frames
        while remaining > 0 {
            let count = min(remaining, chunk)
            buffer.frameLength = count
            for channel in 0..<Int(buffer.format.channelCount) {
                buffer.floatChannelData![channel].update(repeating: 0, count: Int(count))
            }
            try destination.write(from: buffer)
            remaining -= count
        }
    }

    private static func convert(_ source: AVAudioFile, to destination: AVAudioFile) throws {
        let inputFormat = source.processingFormat
        let outputFormat = destination.processingFormat
        guard let converter = AVAudioConverter(from: inputFormat, to: outputFormat),
              let input = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: chunk),
              let output = AVAudioPCMBuffer(
                  pcmFormat: outputFormat,
                  frameCapacity: AVAudioFrameCount(Double(chunk) * outputFormat.sampleRate / inputFormat.sampleRate) + 1024
              ) else { throw JoinError.conversionUnavailable }
        // Mono into stereo: put the voice in both ears instead of only the left one.
        if inputFormat.channelCount == 1, outputFormat.channelCount == 2 {
            converter.channelMap = [0, 0]
        }

        source.framePosition = 0
        var readError: Error?
        while true {
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, inputStatus in
                do {
                    guard source.framePosition < source.length else {
                        inputStatus.pointee = .endOfStream
                        return nil
                    }
                    try source.read(into: input)
                    inputStatus.pointee = input.frameLength > 0 ? .haveData : .endOfStream
                    return input.frameLength > 0 ? input : nil
                } catch {
                    readError = error
                    inputStatus.pointee = .endOfStream
                    return nil
                }
            }
            if let error { throw error }
            if let readError { throw readError }
            if output.frameLength > 0 { try destination.write(from: output) }
            if status == .endOfStream || status == .error { break }
        }
    }
}
