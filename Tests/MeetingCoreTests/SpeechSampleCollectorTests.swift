import Testing
@testable import MeetingCore

@Suite("SpeechSampleCollector")
struct SpeechSampleCollectorTests {
    let loud = [Float](repeating: 0.2, count: 1_600)
    let quiet = [Float](repeating: 0.0005, count: 1_600)

    @Test func handsOverTheAudioOnceThereIsEnoughSpeech() {
        var collector = SpeechSampleCollector(sampleRate: 16_000, seconds: 1)
        for _ in 0..<9 { #expect(collector.add(loud) == nil) }
        let ready = collector.add(loud)
        #expect(ready?.count == 16_000)
    }

    @Test func silenceDoesNotCount() {
        var collector = SpeechSampleCollector(sampleRate: 16_000, seconds: 1)
        for _ in 0..<50 { #expect(collector.add(quiet) == nil) }
    }

    @Test func handsOverOnlyOnce() {
        var collector = SpeechSampleCollector(sampleRate: 16_000, seconds: 0.1)
        #expect(collector.add(loud) != nil)
        #expect(collector.add(loud) == nil)
    }
}

@Suite("CaptionUpdate.shifted")
struct CaptionUpdateShiftTests {
    @Test func movesTheTimesLater() {
        let update = CaptionUpdate(track: .microphone, start: 1, end: 2, text: "hola", isFinal: true)
        let moved = update.shifted(by: 30)
        #expect(moved == CaptionUpdate(track: .microphone, start: 31, end: 32, text: "hola", isFinal: true))
    }
}
