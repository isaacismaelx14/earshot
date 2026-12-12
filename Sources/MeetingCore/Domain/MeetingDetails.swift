import Foundation

/// What the user tells us about a meeting: a title, and the language it is spoken in.
public struct MeetingDetails: Codable, Equatable, Sendable {
    public let title: String?
    /// ISO code; `nil` means use the app-wide setting.
    public let language: String?

    public init(title: String? = nil, language: String? = nil) {
        self.title = Self.nonBlank(title)
        self.language = Self.nonBlank(language)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            title: try container.decodeIfPresent(String.self, forKey: .title),
            language: try container.decodeIfPresent(String.self, forKey: .language)
        )
    }

    private static func nonBlank(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}

/// Loudness of a block of samples, mapped to 0…1 for meters.
public enum AudioLevel {
    static let floorDB: Float = -55
    static let ceilingDB: Float = -12

    public static func normalized(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
        guard rms > 0 else { return 0 }
        let db = 20 * log10f(rms)
        return min(1, max(0, (db - floorDB) / (ceilingDB - floorDB)))
    }
}
