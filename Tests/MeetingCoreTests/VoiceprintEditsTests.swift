import Testing
@testable import MeetingCore

@Suite("VoiceprintEdits")
struct VoiceprintEditsTests {
    let ana = Voiceprint(name: "Ana", embedding: [1, 0])
    let bea = Voiceprint(name: "Bea", embedding: [0, 1])

    @Test func renameKeepsTheVoice() {
        let edited = VoiceprintEdits.renaming("Ana", to: "Ana López", in: [ana, bea])
        #expect(edited == [Voiceprint(name: "Ana López", embedding: [1, 0]), bea])
    }

    @Test func renamingOntoAnotherVoiceMergesThem() {
        let edited = VoiceprintEdits.renaming("Ana", to: "Bea", in: [ana, bea])
        #expect(edited.map(\.name) == ["Bea"])
    }

    @Test func removeDropsOnlyThatVoice() {
        #expect(VoiceprintEdits.removing("Ana", from: [ana, bea]) == [bea])
    }

    @Test func mergeAveragesTheVoicesUnderTheKeptName() throws {
        let edited = VoiceprintEdits.merging("Ana", into: "Bea", in: [ana, bea])
        let merged = try #require(edited.first)
        #expect(edited.count == 1)
        #expect(merged.name == "Bea")
        // Both voices still match the merged one equally well.
        let toAna = SpeakerMatcher.cosineSimilarity(merged.embedding, ana.embedding)
        let toBea = SpeakerMatcher.cosineSimilarity(merged.embedding, bea.embedding)
        #expect(abs(toAna - toBea) < 0.0001)
        #expect(toAna > 0.7)
    }

    @Test func mergingAnUnknownVoiceChangesNothing() {
        #expect(VoiceprintEdits.merging("Zoe", into: "Bea", in: [ana, bea]) == [ana, bea])
    }
}
