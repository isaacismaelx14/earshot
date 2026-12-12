import Foundation
import MeetingCore
import Testing
@testable import MeetingAdapters

@Suite("SessionFiles.newSession")
struct SessionFilesNewSessionTests {
    @Test func doesNotReuseTheFolderOfARecordingFromTheSameMinute() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("earshot-tests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let files = SessionFiles(root: root)
        let start = Date()
        let first = files.newSession(startingAt: start)
        try FileManager.default.createDirectory(at: first.directory, withIntermediateDirectories: true)

        let second = files.newSession(startingAt: start.addingTimeInterval(1))

        #expect(second.directory != first.directory)
    }
}
