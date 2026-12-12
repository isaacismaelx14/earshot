/// Rules for cutting a live audio stream into pieces a speech model can transcribe.
public struct ChunkPolicy: Sendable {
    public let sampleRate: Int
    /// Shortest chunk worth transcribing: too little context hurts accuracy.
    public let minSeconds: Double
    /// Longest wait before cutting anyway, when nobody pauses.
    public let maxSeconds: Double
    /// How long a pause must be to count as a sentence boundary.
    public let silenceSeconds: Double
    /// Peak amplitude below which audio counts as silence.
    public let silenceThreshold: Float

    public init(
        sampleRate: Int = 16_000,
        minSeconds: Double = 3,
        maxSeconds: Double = 12,
        silenceSeconds: Double = 0.4,
        silenceThreshold: Float = 0.01
    ) {
        self.sampleRate = sampleRate
        self.minSeconds = minSeconds
        self.maxSeconds = maxSeconds
        self.silenceSeconds = silenceSeconds
        self.silenceThreshold = silenceThreshold
    }

    var minSamples: Int { Int(minSeconds * Double(sampleRate)) }
    var maxSamples: Int { Int(maxSeconds * Double(sampleRate)) }
    var silenceSamples: Int { max(1, Int(silenceSeconds * Double(sampleRate))) }
}

/// Finds where to cut buffered audio so words are not split in half.
public enum ChunkSplitter {
    /// - Returns: the sample index to cut at (exclusive end of the chunk), or `nil` to keep waiting.
    ///   Prefers the middle of the first pause after the minimum length; forces a cut at the maximum.
    public static func cutIndex(in samples: [Float], policy: ChunkPolicy) -> Int? {
        guard samples.count >= policy.minSamples else { return nil }

        let window = policy.silenceSamples
        var start = policy.minSamples
        while start + window <= samples.count, start + window / 2 <= policy.maxSamples {
            if let loud = samples[start..<start + window].lastIndex(where: { abs($0) > policy.silenceThreshold }) {
                start = loud + 1  // No window containing this sample can be silent.
            } else {
                return start + window / 2
            }
        }
        return samples.count >= policy.maxSamples ? policy.maxSamples : nil
    }

    public static func isSilent<C: Collection>(_ samples: C, policy: ChunkPolicy) -> Bool where C.Element == Float {
        samples.allSatisfy { abs($0) <= policy.silenceThreshold }
    }
}
