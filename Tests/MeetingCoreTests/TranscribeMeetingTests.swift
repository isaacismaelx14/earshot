import Foundation
import Testing
@testable import MeetingCore

@Suite("TranscribeMeeting")
struct TranscribeMeetingTests {
    struct FakeTranscriber: Transcriber {
        let byFile: [String: [TimedText]]
        func transcribe(_ url: URL) async throws -> [TimedText] { byFile[url.lastPathComponent] ?? [] }
    }

    struct FakeDiarizer: Diarizer {
        let output: Diarization
        func diarize(_ url: URL) async throws -> Diarization { output }
    }

    final class InMemoryVoiceprints: VoiceprintStore, @unchecked Sendable {
        var stored: [Voiceprint]
        init(_ stored: [Voiceprint]) { self.stored = stored }
        func all() throws -> [Voiceprint] { stored }
        func save(_ voiceprint: Voiceprint) throws { stored.append(voiceprint) }
        func replaceAll(with voiceprints: [Voiceprint]) throws { stored = voiceprints }
    }

    let session = RecordingSession(directory: URL(fileURLWithPath: "/tmp/meeting"))

    @Test func namesKnownVoicesAndKeepsUnknownSpeakerIds() async throws {
        let useCase = TranscribeMeeting(
            transcriber: FakeTranscriber(byFile: [
                "mic.wav": [TimedText(start: 0, end: 1, text: "Hola")],
                "system.wav": [
                    TimedText(start: 2, end: 3, text: "Buenas"),
                    TimedText(start: 4, end: 5, text: "Qué tal"),
                ],
            ]),
            diarizer: FakeDiarizer(output: Diarization(
                turns: [
                    SpeakerTurn(speakerId: "S1", start: 2, end: 3),
                    SpeakerTurn(speakerId: "S2", start: 4, end: 5),
                ],
                embeddings: ["S1": [1, 0], "S2": [0, 1]]
            )),
            voiceprints: InMemoryVoiceprints([Voiceprint(name: "Juan", embedding: [1, 0])]),
            myName: "Alex"
        )

        let result = try await useCase.run(session)

        #expect(result.utterances.map(\.speaker) == ["Alex", "Juan", "S2"])
        #expect(result.unknownSpeakers == ["S2": [0, 1]])
    }

    @Test func enrollSavesVoiceprintForUnknownSpeaker() throws {
        let store = InMemoryVoiceprints([])
        try EnrollSpeaker(voiceprints: store).run(name: "María", embedding: [0.5, 0.5])
        #expect(store.stored == [Voiceprint(name: "María", embedding: [0.5, 0.5])])
    }
}
