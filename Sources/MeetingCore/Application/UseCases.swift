import Foundation

public struct MeetingTranscript: Sendable {
    public let utterances: [Utterance]
    /// Speakers that matched no enrolled voice, keyed by their diarization id.
    public let unknownSpeakers: [String: [Float]]
}

public struct TranscribeMeeting: Sendable {
    let transcriber: any Transcriber
    let diarizer: any Diarizer
    let voiceprints: any VoiceprintStore
    let myName: String
    let matchThreshold: Float

    public init(
        transcriber: any Transcriber,
        diarizer: any Diarizer,
        voiceprints: any VoiceprintStore,
        myName: String,
        matchThreshold: Float = 0.7
    ) {
        self.transcriber = transcriber
        self.diarizer = diarizer
        self.voiceprints = voiceprints
        self.myName = myName
        self.matchThreshold = matchThreshold
    }

    public func run(_ session: RecordingSession) async throws -> MeetingTranscript {
        async let mine = transcriber.transcribe(session.microphoneTrack)
        async let others = transcriber.transcribe(session.systemTrack)
        async let diarization = diarizer.diarize(session.systemTrack)

        let speakers = try await diarization
        let matcher = SpeakerMatcher(voiceprints: try voiceprints.all(), threshold: matchThreshold)
        let names = speakers.embeddings.compactMapValues(matcher.match)
        let unknown = speakers.embeddings.filter { names[$0.key] == nil }

        let othersText = try await others
        let utterances = TranscriptAssembler(myName: myName).assemble(
            mine: EchoFilter.removeEcho(from: try await mine, heardIn: othersText),
            others: othersText,
            turns: speakers.turns,
            names: names
        )
        return MeetingTranscript(utterances: utterances, unknownSpeakers: unknown)
    }
}

public struct EnrollSpeaker: Sendable {
    let voiceprints: any VoiceprintStore

    public init(voiceprints: any VoiceprintStore) {
        self.voiceprints = voiceprints
    }

    public func run(name: String, embedding: [Float]) throws {
        try voiceprints.save(Voiceprint(name: name, embedding: embedding))
    }
}
