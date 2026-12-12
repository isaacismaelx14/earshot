import Foundation
import MeetingCore
import Testing
@testable import MeetingAdapters

@Suite("JSONVoiceprintStore")
struct JSONVoiceprintStoreTests {
    @Test func replaceAllKeepsOnlyTheGivenVoices() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voices-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = JSONVoiceprintStore(url: url)
        try store.save(Voiceprint(name: "Ana", embedding: [1]))
        try store.save(Voiceprint(name: "Bea", embedding: [2]))

        try store.replaceAll(with: [Voiceprint(name: "Bea", embedding: [2])])

        #expect(try store.all() == [Voiceprint(name: "Bea", embedding: [2])])
    }
}
