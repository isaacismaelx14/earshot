/// Resolves an anonymous voice embedding to an enrolled person by cosine similarity.
public struct SpeakerMatcher: Sendable {
    public let voiceprints: [Voiceprint]
    public let threshold: Float

    public init(voiceprints: [Voiceprint], threshold: Float) {
        self.voiceprints = voiceprints
        self.threshold = threshold
    }

    public func match(_ embedding: [Float]) -> String? {
        voiceprints
            .filter { $0.embedding.count == embedding.count }
            .map { ($0.name, Self.cosineSimilarity($0.embedding, embedding)) }
            .filter { $0.1 >= threshold }
            .max { $0.1 < $1.1 }?
            .0
    }

    public static func cosineSimilarity(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return 0 }
        var dot: Float = 0, normA: Float = 0, normB: Float = 0
        for i in a.indices {
            dot += a[i] * b[i]
            normA += a[i] * a[i]
            normB += b[i] * b[i]
        }
        let denominator = normA.squareRoot() * normB.squareRoot()
        return denominator == 0 ? 0 : dot / denominator
    }
}
