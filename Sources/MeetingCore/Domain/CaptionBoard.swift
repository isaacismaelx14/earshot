import Foundation

/// A result from a streaming recognizer: either a guess that may still change, or final text.
public struct CaptionUpdate: Equatable, Sendable {
    public let track: AudioTrack
    public let start: Double
    public let end: Double
    public let text: String
    public let isFinal: Bool

    public init(track: AudioTrack, start: Double, end: Double, text: String, isFinal: Bool) {
        self.track = track
        self.start = start
        self.end = end
        self.text = text
        self.isFinal = isFinal
    }
}

extension CaptionUpdate {
    /// The same update moved later: a recognizer restarted mid-meeting counts from zero again.
    public func shifted(by seconds: Double) -> CaptionUpdate {
        CaptionUpdate(track: track, start: start + seconds, end: end + seconds, text: text, isFinal: isFinal)
    }
}

/// What a speaker said in one go: settled text plus the words still being recognized.
public struct CaptionParagraph: Equatable, Sendable {
    public let speaker: String
    public let start: Double
    public var text: String
    public var pending: String

    public init(speaker: String, start: Double, text: String, pending: String) {
        self.speaker = speaker
        self.start = start
        self.text = text
        self.pending = pending
    }
}

/// Live captions for both sides of a call, built from streaming recognition results.
public struct CaptionBoard: Sendable {
    /// A silence longer than this starts a new paragraph even for the same speaker.
    static let pauseGap: Double = 3

    private struct Piece {
        let start: Double
        let end: Double
        let text: String
    }

    private let labels: [AudioTrack: String]
    private var finals: [AudioTrack: [Piece]] = [:]
    private var guesses: [AudioTrack: Piece] = [:]

    public init(labels: [AudioTrack: String]) {
        self.labels = labels
    }

    public mutating func apply(_ update: CaptionUpdate) {
        let text = update.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let piece = Piece(start: update.start, end: update.end, text: text)
        if update.isFinal {
            if !text.isEmpty { finals[update.track, default: []].append(piece) }
            // The guess covered this stretch; the next guess will cover what follows.
            if let guess = guesses[update.track], guess.start < update.end { guesses[update.track] = nil }
        } else {
            guesses[update.track] = text.isEmpty ? nil : piece
        }
    }

    public var paragraphs: [CaptionParagraph] {
        let pieces = AudioTrack.allCases.flatMap { track in
            (finals[track] ?? []).map { (track, $0, true) } + (guesses[track].map { [(track, $0, false)] } ?? [])
        }
        .sorted { $0.1.start < $1.1.start }

        var result: [CaptionParagraph] = []
        var lastEnd: [Int: Double] = [:]
        for (track, piece, isFinal) in pieces {
            let speaker = labels[track] ?? "\(track)"
            if let last = result.last, last.speaker == speaker,
               piece.start - (lastEnd[result.count - 1] ?? piece.start) < Self.pauseGap {
                let index = result.count - 1
                if isFinal {
                    result[index].text = Self.join(result[index].text, piece.text)
                } else {
                    result[index].pending = Self.join(result[index].pending, piece.text)
                }
                lastEnd[index] = max(lastEnd[index] ?? 0, piece.end)
            } else {
                result.append(CaptionParagraph(
                    speaker: speaker, start: piece.start,
                    text: isFinal ? piece.text : "", pending: isFinal ? "" : piece.text
                ))
                lastEnd[result.count - 1] = piece.end
            }
        }
        return result
    }

    private static func join(_ a: String, _ b: String) -> String {
        a.isEmpty ? b : a + " " + b
    }
}
