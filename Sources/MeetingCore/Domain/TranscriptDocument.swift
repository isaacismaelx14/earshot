import Foundation

/// A meeting's transcript as data: lines with timings, so they can be played back and edited.
public struct TranscriptDocument: Codable, Equatable, Sendable {
    /// Playback length of the last line of a parsed transcript, whose end time was never stored.
    public static let openEndedSeconds: Double = 600

    /// The speaker recorded from the microphone; everyone else comes from the system track.
    public var me: String
    public var utterances: [Utterance]

    public init(me: String, utterances: [Utterance]) {
        self.me = me
        self.utterances = utterances
    }

    public struct Speaker: Equatable, Sendable {
        public let name: String
        public let lines: Int
        public let seconds: Double
    }

    public func track(of utterance: Utterance) -> AudioTrack {
        utterance.speaker == me ? .microphone : .system
    }

    /// Everyone who speaks, in order of first appearance.
    public var speakers: [Speaker] {
        var order: [String] = []
        var totals: [String: (lines: Int, seconds: Double)] = [:]
        for utterance in utterances {
            if totals[utterance.speaker] == nil { order.append(utterance.speaker) }
            let current = totals[utterance.speaker] ?? (0, 0)
            totals[utterance.speaker] = (current.lines + 1, current.seconds + utterance.end - utterance.start)
        }
        return order.map { Speaker(name: $0, lines: totals[$0]!.lines, seconds: totals[$0]!.seconds) }
    }

    /// Renames a speaker, or merges them into another one when `newName` already speaks.
    /// My own lines come from another track, so they are never relabelled in either direction.
    public func relabeling(_ speaker: String, as newName: String) -> TranscriptDocument {
        let target = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty, speaker != me, target != me, speaker != target else { return self }
        let relabelled = utterances.map {
            $0.speaker == speaker ? Utterance(speaker: target, start: $0.start, end: $0.end, text: $0.text) : $0
        }
        return TranscriptDocument(me: me, utterances: TranscriptAssembler.mergeConsecutive(relabelled))
    }

    /// Ids the diarizer gives to voices it does not recognize ("S1", "S2"…, or "Unknown").
    public static func isAnonymous(_ speaker: String) -> Bool {
        if speaker == TranscriptAssembler.unknownSpeaker { return true }
        guard speaker.count > 1, speaker.first == "S" else { return false }
        return speaker.dropFirst().allSatisfy(\.isNumber)
    }

    /// Reads a transcript written by `TranscriptFormatter`. Each line ends where the next begins.
    public static func parse(markdown: String, me: String) -> TranscriptDocument {
        let parsed = markdown.components(separatedBy: "\n\n").compactMap(parseLine)
        let utterances = parsed.enumerated().map { index, line in
            let end = index + 1 < parsed.count ? parsed[index + 1].start : line.start + openEndedSeconds
            return Utterance(speaker: line.speaker, start: line.start, end: end, text: line.text)
        }
        return TranscriptDocument(me: me, utterances: utterances)
    }

    /// `**[HH:MM:SS] Speaker:** text`
    private static func parseLine(_ raw: String) -> (speaker: String, start: Double, text: String)? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard line.hasPrefix("**["),
              let closeBracket = line.range(of: "] "),
              let headerEnd = line.range(of: ":** ") ?? line.range(of: ":**", options: .backwards),
              closeBracket.upperBound <= headerEnd.lowerBound else { return nil }

        let parts = line[line.index(line.startIndex, offsetBy: 3)..<closeBracket.lowerBound]
            .split(separator: ":")
            .compactMap { Double($0) }
        guard parts.count == 3 else { return nil }

        return (
            speaker: String(line[closeBracket.upperBound..<headerEnd.lowerBound]),
            start: parts[0] * 3600 + parts[1] * 60 + parts[2],
            text: String(line[headerEnd.upperBound...]).trimmingCharacters(in: .whitespaces)
        )
    }
}
