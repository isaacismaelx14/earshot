import Foundation

public enum AudioTrack: Sendable, Hashable, CaseIterable {
    case microphone
    case system
}

/// Fast speech-to-text over short in-memory chunks (16 kHz mono), used while recording.
public protocol LiveTranscriber: Sendable {
    func transcribe(_ samples: [Float]) async throws -> String
}

/// A rough transcript built while the meeting is happening.
///
/// Audio is fed in from real-time callbacks, cut at pauses, and transcribed one chunk at a time.
/// Speakers are only "me" and "everyone else"; the full transcription after recording replaces this.
public actor LiveTranscription {
    private let transcriber: any LiveTranscriber
    private let policy: ChunkPolicy
    private let labels: [AudioTrack: String]
    private nonisolated let buffers: [AudioTrack: SampleBuffer]
    private var chunks: [Utterance] = []

    /// Merged, chronological lines.
    public private(set) var lines: [Utterance] = []
    /// Chunks the model failed on; they are skipped, not retried.
    public private(set) var failures = 0

    public init(transcriber: any LiveTranscriber, policy: ChunkPolicy = ChunkPolicy(), labels: [AudioTrack: String]) {
        self.transcriber = transcriber
        self.policy = policy
        self.labels = labels
        self.buffers = Dictionary(uniqueKeysWithValues: AudioTrack.allCases.map { ($0, SampleBuffer()) })
    }

    /// Called from audio callbacks. Synchronous and ordered, so no audio is lost or reordered.
    public nonisolated func ingest(_ samples: [Float], from track: AudioTrack) {
        buffers[track]?.append(samples)
    }

    /// Transcribes every chunk that is ready. Returns whether new lines appeared.
    @discardableResult
    public func process() async -> Bool {
        var changed = false
        for track in AudioTrack.allCases {
            guard let buffer = buffers[track] else { continue }
            while let chunk = buffer.takeChunk(policy: policy) {
                guard !ChunkSplitter.isSilent(chunk.samples, policy: policy) else { continue }
                do {
                    let text = try await transcriber.transcribe(chunk.samples)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { continue }
                    chunks.append(Utterance(
                        speaker: labels[track] ?? "\(track)",
                        start: Double(chunk.startSample) / Double(policy.sampleRate),
                        end: Double(chunk.startSample + chunk.samples.count) / Double(policy.sampleRate),
                        text: text
                    ))
                    changed = true
                } catch {
                    failures += 1
                }
            }
        }
        if changed {
            lines = TranscriptAssembler.mergeConsecutive(chunks.sorted { $0.start < $1.start })
        }
        return changed
    }
}

/// Thread-safe audio accumulator that remembers how many samples it has handed out.
final class SampleBuffer: @unchecked Sendable {
    struct Chunk {
        let startSample: Int
        let samples: [Float]
    }

    private let lock = NSLock()
    private var pending: [Float] = []
    private var consumed = 0

    func append(_ samples: [Float]) {
        lock.lock(); defer { lock.unlock() }
        pending.append(contentsOf: samples)
    }

    func takeChunk(policy: ChunkPolicy) -> Chunk? {
        lock.lock(); defer { lock.unlock() }
        guard let cut = ChunkSplitter.cutIndex(in: pending, policy: policy) else { return nil }
        let chunk = Chunk(startSample: consumed, samples: Array(pending[..<cut]))
        pending.removeFirst(cut)
        consumed += cut
        return chunk
    }
}
