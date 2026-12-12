import Testing
@testable import MeetingCore

@Suite("TranscriptFormatter")
struct TranscriptFormatterTests {
    @Test func formatsTimestampsAsHoursMinutesSeconds() {
        #expect(TranscriptFormatter.timestamp(0) == "00:00:00")
        #expect(TranscriptFormatter.timestamp(83.9) == "00:01:23")
        #expect(TranscriptFormatter.timestamp(3_725) == "01:02:05")
    }

    @Test func rendersOneMarkdownLinePerUtterance() {
        let utterances = [
            Utterance(speaker: "Alex", start: 0, end: 2, text: "Hola"),
            Utterance(speaker: "Juan", start: 65, end: 70, text: "Qué tal"),
        ]
        let expected = """
        **[00:00:00] Alex:** Hola

        **[00:01:05] Juan:** Qué tal
        """
        #expect(TranscriptFormatter.markdown(utterances) == expected)
    }
}
