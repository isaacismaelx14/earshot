import Foundation

/// Builds a single speaker-labelled transcript from the two recorded tracks.
///
/// The microphone track is always "me"; only the system track needs diarization,
/// which is why recording the tracks separately pays off.
public struct TranscriptAssembler: Sendable {
    public static let unknownSpeaker = "Unknown"

    public let myName: String

    public init(myName: String) {
        self.myName = myName
    }

    /// - Parameter names: speaker id → person name, for the ids already recognized.
    public func assemble(
        mine: [TimedText],
        others: [TimedText],
        turns: [SpeakerTurn],
        names: [String: String]
    ) -> [Utterance] {
        let fromMe = mine.map { Utterance(speaker: myName, start: $0.start, end: $0.end, text: $0.text) }
        let fromOthers = others.map { segment in
            let label = (Self.dominantSpeaker(for: segment, in: turns) ?? Self.nearestSpeaker(to: segment, in: turns))
                .map { names[$0] ?? $0 } ?? Self.unknownSpeaker
            return Utterance(speaker: label, start: segment.start, end: segment.end, text: segment.text)
        }

        let ordered = (fromMe + fromOthers)
            .map { Utterance(speaker: $0.speaker, start: $0.start, end: $0.end, text: $0.text.trimmed) }
            .filter { $0.text.contains(where: \.isLetter) }
            .sorted { $0.start < $1.start }

        return Self.mergeConsecutive(ordered)
    }

    static func dominantSpeaker(for segment: TimedText, in turns: [SpeakerTurn]) -> String? {
        turns
            .map { ($0.speakerId, overlap(segment.start, segment.end, $0.start, $0.end)) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }?
            .0
    }

    /// Diarization leaves gaps around short replies; the closest turn is almost always right.
    static func nearestSpeaker(to segment: TimedText, in turns: [SpeakerTurn]) -> String? {
        turns
            .min { distance(segment, $0) < distance(segment, $1) }?
            .speakerId
    }

    static func distance(_ segment: TimedText, _ turn: SpeakerTurn) -> Double {
        max(0, turn.start - segment.end, segment.start - turn.end)
    }

    static func overlap(_ aStart: Double, _ aEnd: Double, _ bStart: Double, _ bEnd: Double) -> Double {
        max(0, min(aEnd, bEnd) - max(aStart, bStart))
    }

    static func mergeConsecutive(_ utterances: [Utterance]) -> [Utterance] {
        utterances.reduce(into: []) { merged, next in
            guard let last = merged.last, last.speaker == next.speaker else {
                merged.append(next)
                return
            }
            merged[merged.count - 1] = Utterance(
                speaker: last.speaker,
                start: last.start,
                end: max(last.end, next.end),
                text: last.text + " " + next.text
            )
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
