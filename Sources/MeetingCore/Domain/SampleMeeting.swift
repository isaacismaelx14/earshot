/// A short made-up meeting added during onboarding, to try the transcript view without recording.
public enum SampleMeeting {
    public static let details = MeetingDetails(title: "Sample meeting: Welcome to Earshot", language: "en")

    private static let guest = "Sam"

    public static func document(me: String) -> TranscriptDocument {
        let script: [(speaker: String, text: String)] = [
            (me, "Hi Sam, thanks for joining. Earshot is recording both of us right now."),
            (guest, "Nice. So my voice comes from the meeting app and yours from the microphone?"),
            (me, "Exactly. That's how it knows who said what, and it never sends the audio anywhere."),
            (guest, "What if it picks the wrong language?"),
            (me, "Use Transcribe again and choose the language. You can also set it before you record."),
            (guest, "And if it gets my name wrong?"),
            (me, "Click a speaker's name at the top to rename them. Earshot remembers voices for next time."),
        ]
        var clock = 0.0
        let utterances = script.map { line in
            let seconds = Double(line.text.split(separator: " ").count) * 0.4
            defer { clock += seconds + 0.6 }
            return Utterance(speaker: line.speaker, start: clock, end: clock + seconds, text: line.text)
        }
        return TranscriptDocument(me: me, utterances: utterances)
    }
}
