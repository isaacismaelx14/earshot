/// Whisper invents short phrases ("Thank you.", "Awesome.") over silence, such as a muted
/// microphone or the gaps while someone else talks. Those spans are about 40 dB quieter than speech.
public enum SilentSegmentFilter {
    /// Below this RMS level a span has no speech. Measured: invented lines sat near -71 dB,
    /// speech at -20 to -30 dB, so -50 leaves about 20 dB of margin on each side.
    public static let speechThresholdDB: Float = -50

    /// - Parameter levelDB: the RMS level of a segment's audio, or `nil` when it can't be measured.
    public static func keepingSpeech(_ segments: [TimedText], levelDB: (TimedText) -> Float?) -> [TimedText] {
        segments.filter { segment in
            guard let level = levelDB(segment) else { return true }
            return level >= speechThresholdDB
        }
    }
}
