public enum TranscriptFormatter {
    public static func markdown(_ utterances: [Utterance]) -> String {
        utterances
            .map { "**[\(timestamp($0.start))] \($0.speaker):** \($0.text)" }
            .joined(separator: "\n\n")
    }

    public static func timestamp(_ seconds: Double) -> String {
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return [hours, minutes, secs].map { $0 < 10 ? "0\($0)" : "\($0)" }.joined(separator: ":")
    }
}
