import Testing
@testable import MeetingCore

@Suite("SpeakerMatcher")
struct SpeakerMatcherTests {
    let alice = Voiceprint(name: "Alice", embedding: [1, 0, 0])
    let bob = Voiceprint(name: "Bob", embedding: [0, 1, 0])

    @Test func returnsClosestKnownVoiceAboveThreshold() {
        let matcher = SpeakerMatcher(voiceprints: [alice, bob], threshold: 0.7)
        #expect(matcher.match([0.9, 0.1, 0]) == "Alice")
        #expect(matcher.match([0.1, 0.95, 0]) == "Bob")
    }

    @Test func returnsNilWhenNoVoiceIsSimilarEnough() {
        let matcher = SpeakerMatcher(voiceprints: [alice, bob], threshold: 0.7)
        #expect(matcher.match([0, 0, 1]) == nil)
    }

    @Test func returnsNilWithoutEnrolledVoices() {
        #expect(SpeakerMatcher(voiceprints: [], threshold: 0.5).match([1, 0, 0]) == nil)
    }

    @Test func ignoresVoiceprintsWithMismatchedDimensions() {
        let odd = Voiceprint(name: "Odd", embedding: [1, 0])
        let matcher = SpeakerMatcher(voiceprints: [odd], threshold: 0.1)
        #expect(matcher.match([1, 0, 0]) == nil)
    }

    @Test func cosineSimilarityIsScaleInvariant() {
        #expect(abs(SpeakerMatcher.cosineSimilarity([2, 0], [5, 0]) - 1) < 1e-6)
        #expect(SpeakerMatcher.cosineSimilarity([0, 0], [1, 0]) == 0)
    }
}
