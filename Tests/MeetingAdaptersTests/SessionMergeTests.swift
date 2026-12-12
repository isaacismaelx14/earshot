import AVFoundation
import Foundation
import MeetingCore
import Testing
@testable import MeetingAdapters

@Suite("SessionFiles.merge")
struct SessionMergeTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("merge-\(UUID())")

    func session(_ name: String, micSeconds: Double, systemSeconds: Double) throws -> RecordingSession {
        let session = RecordingSession(directory: root.appendingPathComponent(name))
        try FileManager.default.createDirectory(at: session.directory, withIntermediateDirectories: true)
        try write(session.microphoneTrack, seconds: micSeconds)
        try write(session.systemTrack, seconds: systemSeconds)
        return session
    }

    func write(_ url: URL, seconds: Double) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(seconds * 16_000))!
        buffer.frameLength = buffer.frameCapacity
        try file.write(from: buffer)
    }

    @Test func secondPartStartsInSyncOnBothTracks() throws {
        let files = SessionFiles(root: root)
        let earlier = try session("2026-12-11_14-04", micSeconds: 2, systemSeconds: 1.5)
        let later = try session("2026-12-11_14-05", micSeconds: 1, systemSeconds: 1)
        try files.save(MeetingDetails(title: "Standup"), in: later)
        try "old".write(to: earlier.transcript, atomically: true, encoding: .utf8)

        try files.merge(later, into: earlier)

        // The shorter system track is padded to 2 s so both continue at the same moment.
        #expect(try AVAudioFile(forReading: earlier.microphoneTrack).length == 48_000)
        #expect(try AVAudioFile(forReading: earlier.systemTrack).length == 48_000)
        #expect(files.transcript(of: earlier) == nil)
        #expect(files.details(of: earlier).title == "Standup")
        #expect(!FileManager.default.fileExists(atPath: later.directory.path))
    }
}
