import FluidAudio
import Foundation
import MeetingCore

/// Local who-spoke-when with FluidAudio's offline pyannote pipeline (CoreML).
public struct FluidAudioDiarizer: MeetingCore.Diarizer {
    public init() {}

    public func diarize(_ url: URL) async throws -> Diarization {
        let empty = Diarization(turns: [], embeddings: [:])
        guard try AudioFileInfo.frameCount(url) > 0 else { return empty }

        // OfflineDiarizerManager is not Sendable, so it lives only inside this call.
        // Models are cached on disk after the first download, so re-preparing is cheap.
        let manager = OfflineDiarizerManager(config: .default)
        try await manager.prepareModels()
        let result: DiarizationResult
        do {
            result = try await manager.process(url)
        } catch OfflineDiarizationError.noSpeechDetected {
            return empty  // Nobody else talked: a valid meeting, not a failure.
        }
        let turns = result.segments.map {
            SpeakerTurn(
                speakerId: $0.speakerId,
                start: Double($0.startTimeSeconds),
                end: Double($0.endTimeSeconds)
            )
        }
        let embeddings = result.speakerDatabase ?? Self.averageEmbeddings(result.segments)
        return Diarization(turns: turns, embeddings: embeddings)
    }

    /// Fallback when the pipeline does not expose a speaker database: mean of each speaker's segment embeddings.
    static func averageEmbeddings(_ segments: [TimedSpeakerSegment]) -> [String: [Float]] {
        Dictionary(grouping: segments.filter { !$0.embedding.isEmpty }, by: \.speakerId)
            .mapValues { group in
                let dimension = group[0].embedding.count
                var sum = [Float](repeating: 0, count: dimension)
                for segment in group where segment.embedding.count == dimension {
                    for i in 0..<dimension { sum[i] += segment.embedding[i] }
                }
                return sum.map { $0 / Float(group.count) }
            }
    }
}
