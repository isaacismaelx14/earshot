import Foundation
import Testing
@testable import MeetingCore

@Suite("MeetingDetails")
struct MeetingDetailsTests {
    @Test func blankTitlesAndLanguagesCountAsUnset() {
        let details = MeetingDetails(title: "   ", language: "")
        #expect(details.title == nil)
        #expect(details.language == nil)
    }

    @Test func trimsTheTitle() {
        #expect(MeetingDetails(title: "  Weekly sync \n", language: "es").title == "Weekly sync")
    }

    @Test func libraryEntriesCarryTheirDetails() {
        let folder = MeetingFolder(
            directory: URL(fileURLWithPath: "/m/2026-12-11_14-17"),
            hasTranscript: true,
            details: MeetingDetails(title: "Design review", language: "en")
        )
        let entry = MeetingCatalog.entries(from: [folder])[0]
        #expect(entry.details.title == "Design review")
        #expect(entry.details.language == "en")
    }
}

@Suite("AudioLevel")
struct AudioLevelTests {
    @Test func silenceIsZero() {
        #expect(AudioLevel.normalized([Float](repeating: 0, count: 100)) == 0)
        #expect(AudioLevel.normalized([]) == 0)
    }

    @Test func loudSpeechIsNearFull() {
        #expect(AudioLevel.normalized([Float](repeating: 0.5, count: 100)) == 1)
    }

    @Test func quietSoundsLandInBetween() {
        let level = AudioLevel.normalized([Float](repeating: 0.01, count: 100))  // -40 dB
        #expect(level > 0.2 && level < 0.5)
    }
}
