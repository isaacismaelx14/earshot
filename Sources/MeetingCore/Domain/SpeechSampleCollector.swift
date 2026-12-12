/// Gathers a few seconds of audio that has someone speaking, to detect the language from.
/// Silent buffers are skipped so a quiet start doesn't decide the language.
public struct SpeechSampleCollector: Sendable {
    private let needed: Int
    private let threshold: Float
    private var collected: [Float] = []
    private var handedOver = false

    public init(sampleRate: Double, seconds: Double, threshold: Float = 0.01) {
        needed = Int(sampleRate * seconds)
        self.threshold = threshold
        collected.reserveCapacity(needed)
    }

    /// Returns the collected audio once, when there is enough of it.
    public mutating func add(_ samples: [Float]) -> [Float]? {
        guard !handedOver, !samples.isEmpty, Self.rms(samples) >= threshold else { return nil }
        collected.append(contentsOf: samples.prefix(needed - collected.count))
        guard collected.count >= needed else { return nil }
        handedOver = true
        defer { collected = [] }
        return collected
    }

    private static func rms(_ samples: [Float]) -> Float {
        let sum = samples.reduce(Float(0)) { $0 + $1 * $1 }
        return (sum / Float(samples.count)).squareRoot()
    }
}
