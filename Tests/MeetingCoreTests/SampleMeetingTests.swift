import Testing
@testable import MeetingCore

@Suite("SampleMeeting")
struct SampleMeetingTests {
    @Test func youAreOneOfTheSpeakers() {
        let document = SampleMeeting.document(me: "Ana")
        #expect(document.me == "Ana")
        #expect(document.utterances.contains { $0.speaker == "Ana" })
        #expect(document.speakers.count == 2)
    }

    @Test func linesAreInOrderAndDoNotOverlap() {
        let lines = SampleMeeting.document(me: "Me").utterances
        #expect(!lines.isEmpty)
        for (previous, next) in zip(lines, lines.dropFirst()) {
            #expect(previous.end <= next.start)
        }
    }

    @Test func isTitledAsASample() {
        #expect(SampleMeeting.details.title?.contains("Sample") == true)
    }
}
