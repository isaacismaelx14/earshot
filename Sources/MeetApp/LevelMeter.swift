import Foundation
import MeetingCore

/// Recent loudness of each track. Written from audio threads, read by the UI at frame rate.
final class LevelMeter: @unchecked Sendable {
    static let historyLength = 48

    private let lock = NSLock()
    private var history: [AudioTrack: [Float]] = [:]

    func record(_ samples: [Float], from track: AudioTrack) {
        let level = AudioLevel.normalized(samples)
        lock.lock(); defer { lock.unlock() }
        var values = history[track] ?? []
        values.append(level)
        if values.count > Self.historyLength { values.removeFirst(values.count - Self.historyLength) }
        history[track] = values
    }

    /// Oldest first, padded with silence so it always has `historyLength` values.
    func levels(_ track: AudioTrack) -> [Float] {
        lock.lock(); defer { lock.unlock() }
        let values = history[track] ?? []
        return Array(repeating: 0, count: Self.historyLength - values.count) + values
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        history = [:]
    }
}
