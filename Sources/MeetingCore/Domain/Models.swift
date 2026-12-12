import Foundation

/// A piece of recognized speech with its position in the recording, in seconds.
public struct TimedText: Equatable, Sendable {
    public let start: Double
    public let end: Double
    public let text: String

    public init(start: Double, end: Double, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

/// A span of time during which one anonymous speaker was talking.
public struct SpeakerTurn: Equatable, Sendable {
    public let speakerId: String
    public let start: Double
    public let end: Double

    public init(speakerId: String, start: Double, end: Double) {
        self.speakerId = speakerId
        self.start = start
        self.end = end
    }
}

/// Output of a diarization pass: who spoke when, plus one voice embedding per speaker.
public struct Diarization: Equatable, Sendable {
    public let turns: [SpeakerTurn]
    public let embeddings: [String: [Float]]

    public init(turns: [SpeakerTurn], embeddings: [String: [Float]]) {
        self.turns = turns
        self.embeddings = embeddings
    }
}

/// A known person's voice, used to turn anonymous speaker ids into names.
public struct Voiceprint: Codable, Equatable, Sendable {
    public let name: String
    public let embedding: [Float]

    public init(name: String, embedding: [Float]) {
        self.name = name
        self.embedding = embedding
    }
}

/// One line of the final transcript.
public struct Utterance: Codable, Equatable, Sendable {
    public let speaker: String
    public let start: Double
    public let end: Double
    public let text: String

    public init(speaker: String, start: Double, end: Double, text: String) {
        self.speaker = speaker
        self.start = start
        self.end = end
        self.text = text
    }
}

/// A folder holding the two tracks of one meeting: microphone (me) and system audio (others).
public struct RecordingSession: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public var microphoneTrack: URL { directory.appendingPathComponent("mic.wav") }
    public var systemTrack: URL { directory.appendingPathComponent("system.wav") }
    public var transcript: URL { directory.appendingPathComponent("transcript.md") }
    public var unknownSpeakers: URL { directory.appendingPathComponent("unknown-speakers.json") }
    /// Structured copy of the transcript (timings, speakers) used for playback and edits.
    public var transcriptData: URL { directory.appendingPathComponent("transcript.json") }
    /// Title and language the user gave the meeting.
    public var details: URL { directory.appendingPathComponent("meeting.json") }
}
