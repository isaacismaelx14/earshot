import Testing
@testable import MeetingCore

@Suite("TranscriptDocument")
struct TranscriptDocumentTests {
    func line(_ speaker: String, _ start: Double, _ end: Double, _ text: String) -> Utterance {
        Utterance(speaker: speaker, start: start, end: end, text: text)
    }

    @Test func parsesTheMarkdownOfOlderMeetings() {
        let markdown = """
        **[00:00:00] Alex:** Hola, ¿cómo van?

        **[00:01:05] Ana María:** Bien: todo listo.

        **[01:00:00] S2:** Ok
        """
        let document = TranscriptDocument.parse(markdown: markdown, me: "Alex")

        #expect(document.me == "Alex")
        #expect(document.utterances == [
            line("Alex", 0, 65, "Hola, ¿cómo van?"),
            line("Ana María", 65, 3600, "Bien: todo listo."),
            line("S2", 3600, 3600 + TranscriptDocument.openEndedSeconds, "Ok"),
        ])
    }

    @Test func skipsMarkdownThatIsNotATranscriptLine() {
        let document = TranscriptDocument.parse(markdown: "# Title\n\nrandom text", me: "Alex")
        #expect(document.utterances.isEmpty)
    }

    @Test func myLinesComeFromTheMicrophoneTrack() {
        let document = TranscriptDocument(me: "Alex", utterances: [])
        #expect(document.track(of: line("Alex", 0, 1, "a")) == .microphone)
        #expect(document.track(of: line("S1", 0, 1, "a")) == .system)
    }

    @Test func mergingASpeakerJoinsTheirNowConsecutiveLines() {
        let document = TranscriptDocument(me: "Alex", utterances: [
            line("Alex", 0, 2, "Hola"),
            line("S2", 2, 4, "Qué tal"),
            line("S5", 4, 6, "todo bien"),
            line("Alex", 6, 8, "Genial"),
        ])

        let merged = document.relabeling("S5", as: "S2")

        #expect(merged.utterances == [
            line("Alex", 0, 2, "Hola"),
            line("S2", 2, 6, "Qué tal todo bien"),
            line("Alex", 6, 8, "Genial"),
        ])
    }

    @Test func neverRelabelsMeOrIntoMe() {
        let document = TranscriptDocument(me: "Alex", utterances: [
            line("Alex", 0, 2, "Hola"),
            line("S2", 2, 4, "Qué tal"),
        ])
        #expect(document.relabeling("Alex", as: "Ana") == document)
        #expect(document.relabeling("S2", as: "Alex") == document)
        #expect(document.relabeling("S2", as: "  ") == document)
    }

    @Test func summarizesSpeakersInOrderOfAppearance() {
        let document = TranscriptDocument(me: "Alex", utterances: [
            line("S2", 0, 10, "a"),
            line("Alex", 10, 15, "b"),
            line("S2", 15, 20, "c"),
        ])

        #expect(document.speakers == [
            TranscriptDocument.Speaker(name: "S2", lines: 2, seconds: 15),
            TranscriptDocument.Speaker(name: "Alex", lines: 1, seconds: 5),
        ])
    }

    @Test func recognizesAnonymousSpeakerIds() {
        #expect(TranscriptDocument.isAnonymous("S1"))
        #expect(TranscriptDocument.isAnonymous("S12"))
        #expect(TranscriptDocument.isAnonymous(TranscriptAssembler.unknownSpeaker))
        #expect(!TranscriptDocument.isAnonymous("Sara"))
        #expect(!TranscriptDocument.isAnonymous("S"))
    }
}
