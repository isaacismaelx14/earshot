import AVFoundation

/// Serializes buffer writes coming from real-time audio callbacks into one file.
final class AudioFileWriter: @unchecked Sendable {
    private var file: AVAudioFile?
    private let lock = NSLock()

    init(url: URL, format: AVAudioFormat) throws {
        file = try AVAudioFile(
            forWriting: url,
            settings: format.settings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        )
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }
        guard let file else { return }  // Late callbacks after finish() are dropped.
        do {
            try file.write(from: buffer)
        } catch {
            FileHandle.standardError.write(Data("audio write failed: \(error)\n".utf8))
        }
    }

    /// Finalizes the WAV header now. Audio callbacks may still hold this writer for a moment,
    /// so relying on deallocation would leave the file reporting zero frames to whoever reads it next.
    func finish() {
        lock.lock(); defer { lock.unlock() }
        if #available(macOS 15.0, *) { file?.close() }
        file = nil
    }
}
