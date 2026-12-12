import Foundation

/// Without headphones, the microphone also picks up the meeting playing on the speakers, so the
/// other person's words get transcribed twice: once from the meeting audio, once from "me".
/// This removes, from my track, the words that the meeting audio contains at the same moment.
public enum EchoFilter {
    /// How far apart in time the two transcriptions of the same sound can be.
    static let tolerance: Double = 2
    /// Runs of this many words found in the meeting audio count as echo.
    static let phraseLength = 3

    public static func removeEcho(from mine: [TimedText], heardIn others: [TimedText]) -> [TimedText] {
        mine.compactMap { segment in
            let nearby = others.filter {
                $0.start - tolerance <= segment.end && segment.start <= $0.end + tolerance
            }
            guard !nearby.isEmpty else { return segment }
            return strip(segment, heard: nearby.flatMap { normalizedWords($0.text) })
        }
    }

    private static func strip(_ segment: TimedText, heard: [String]) -> TimedText? {
        let words = segment.text.split(whereSeparator: \.isWhitespace).map(String.init)
        let normalized = words.map(normalize)
        let spoken = normalized.indices.filter { !normalized[$0].isEmpty }

        // Short lines ("Claro.", "Thank you.") can't form phrases: echo if every word was heard.
        if spoken.count < phraseLength + 1 {
            let heardSet = Set(heard)
            return spoken.allSatisfy { heardSet.contains(normalized[$0]) } ? nil : segment
        }

        let heardPhrases = Set(phrases(heard))
        var isEcho = Array(repeating: false, count: words.count)
        for start in 0...(spoken.count - phraseLength) {
            let window = spoken[start..<start + phraseLength]
            if heardPhrases.contains(window.map { normalized[$0] }.joined(separator: " ")) {
                // Mark the words and the punctuation-only tokens between them.
                for index in window.first!...window.last! { isEcho[index] = true }
            }
        }

        let kept = words.indices.filter { !isEcho[$0] }.map { words[$0] }
        guard kept.contains(where: { !normalize($0).isEmpty }) else { return nil }
        guard kept.count < words.count else { return segment }
        return TimedText(start: segment.start, end: segment.end, text: kept.joined(separator: " "))
    }

    private static func phrases(_ words: [String]) -> [String] {
        guard words.count >= phraseLength else { return [] }
        return (0...(words.count - phraseLength)).map { words[$0..<$0 + phraseLength].joined(separator: " ") }
    }

    private static func normalizedWords(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace).map { normalize(String($0)) }.filter { !$0.isEmpty }
    }

    /// "¿Qué," → "que"
    static func normalize(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }
}
