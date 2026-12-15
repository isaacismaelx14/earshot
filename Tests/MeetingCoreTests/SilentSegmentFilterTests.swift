import Testing
@testable import MeetingCore

@Suite("SilentSegmentFilter")
struct SilentSegmentFilterTests {
    let speech = TimedText(start: 0, end: 5, text: "Hello, good morning.")
    let invented = TimedText(start: 22.5, end: 52.5, text: "Thank you.")

    @Test func dropsTextOverNearSilentAudio() {
        // Levels measured on a real meeting: Whisper's "Thank you." sat at -71 dB, speech at -20 to -30 dB.
        let levels: [Double: Float] = [0: -26, 22.5: -71]
        let kept = SilentSegmentFilter.keepingSpeech([speech, invented]) { segment in levels[segment.start] }
        #expect(kept == [speech])
    }

    @Test func dropsTextOverDigitalSilence() {
        let kept = SilentSegmentFilter.keepingSpeech([invented]) { _ in -.infinity }
        #expect(kept.isEmpty)
    }

    @Test func keepsQuietButRealSpeech() {
        let kept = SilentSegmentFilter.keepingSpeech([speech]) { _ in -40 }
        #expect(kept == [speech])
    }

    @Test func keepsTextWhenTheLevelIsUnknown() {
        let kept = SilentSegmentFilter.keepingSpeech([speech]) { _ in nil }
        #expect(kept == [speech])
    }
}
