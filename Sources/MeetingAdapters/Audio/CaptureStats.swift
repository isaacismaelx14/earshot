import CoreAudio
import Foundation

/// Counts what a real-time capture callback actually received, to diagnose silent recordings.
public final class CaptureStats: @unchecked Sendable {
    private let lock = NSLock()
    private var callbacks = 0
    private var rejectedBuffers = 0
    private var framesWritten: Int64 = 0
    private var firstLayout: String?
    /// Loudest sample seen in each incoming buffer, by position. Shows which stream carries audio.
    private var peaks: [Float] = []

    func record(_ list: UnsafeMutableAudioBufferListPointer, framesWritten frames: Int64?) {
        lock.lock(); defer { lock.unlock() }
        callbacks += 1
        if firstLayout == nil {
            firstLayout = list.map { "\($0.mNumberChannels)ch/\($0.mDataByteSize)B" }.joined(separator: " + ")
        }
        if peaks.count < list.count { peaks += Array(repeating: 0, count: list.count - peaks.count) }
        for (index, buffer) in list.enumerated() {
            peaks[index] = max(peaks[index], Self.peak(of: buffer))
        }
        if let frames { framesWritten += frames } else { rejectedBuffers += 1 }
    }

    public var hasAudio: Bool {
        lock.lock(); defer { lock.unlock() }
        return framesWritten > 0
    }

    public var summary: String {
        lock.lock(); defer { lock.unlock() }
        let layout = firstLayout.map { "[\($0)]" } ?? "[none]"
        let levels = peaks.map { String(format: "%.3f", $0) }.joined(separator: ", ")
        return "\(callbacks) callbacks, \(framesWritten) frames written, \(rejectedBuffers) rejected, "
            + "first buffer \(layout), peaks [\(levels)]"
    }

    private static func peak(of buffer: AudioBuffer) -> Float {
        guard let data = buffer.mData else { return 0 }
        let samples = data.assumingMemoryBound(to: Float.self)
        var peak: Float = 0
        for i in 0..<Int(buffer.mDataByteSize) / MemoryLayout<Float>.size {
            peak = max(peak, abs(samples[i]))
        }
        return peak
    }
}
