import Foundation
import Testing
@testable import MeetingCore

@Suite("MeetingCatalog")
struct MeetingCatalogTests {
    let utc = TimeZone(identifier: "UTC")!
    let root = URL(fileURLWithPath: "/meetings")

    func date(_ string: String) -> Date {
        ISO8601DateFormatter().date(from: string)!
    }

    @Test func folderNameRoundTripsToTheMinute() {
        let start = date("2026-12-09T11:22:54Z")
        let name = MeetingCatalog.folderName(for: start, timeZone: utc)
        #expect(name == "2026-12-09_11-22")
        #expect(MeetingCatalog.date(fromFolderName: name, timeZone: utc) == date("2026-12-09T11:22:00Z"))
    }

    @Test func aSecondRecordingInTheSameMinuteGetsItsOwnFolder() {
        let start = date("2026-12-09T11:22:54Z")
        let name = MeetingCatalog.folderName(for: start, avoiding: ["2026-12-09_11-22"], timeZone: utc)
        #expect(name == "2026-12-09_11-22-54")
        #expect(MeetingCatalog.date(fromFolderName: name, timeZone: utc) == start)
    }

    @Test func neverReusesATakenFolder() {
        let start = date("2026-12-09T11:22:54Z")
        let taken: Set = ["2026-12-09_11-22", "2026-12-09_11-22-54"]
        let name = MeetingCatalog.folderName(for: start, avoiding: taken, timeZone: utc)
        #expect(!taken.contains(name))
        #expect(name.hasPrefix("2026-12-09_11-22-54"))
    }

    @Test func aFreeMinuteKeepsTheShortName() {
        let start = date("2026-12-09T11:22:54Z")
        #expect(MeetingCatalog.folderName(for: start, avoiding: [], timeZone: utc) == "2026-12-09_11-22")
    }

    @Test func foreignFolderNamesHaveNoDate() {
        #expect(MeetingCatalog.date(fromFolderName: "notes", timeZone: utc) == nil)
    }

    @Test func listsNewestMeetingsFirstAndUndatedLast() {
        let folders = [
            MeetingFolder(directory: root.appendingPathComponent("2026-12-01_09-00"), hasTranscript: true),
            MeetingFolder(directory: root.appendingPathComponent("misc"), hasTranscript: false),
            MeetingFolder(directory: root.appendingPathComponent("2026-12-09_11-22"), hasTranscript: false),
        ]
        let entries = MeetingCatalog.entries(from: folders, timeZone: utc)
        #expect(entries.map(\.id) == ["2026-12-09_11-22", "2026-12-01_09-00", "misc"])
        #expect(entries.map(\.hasTranscript) == [false, true, false])
    }
}
