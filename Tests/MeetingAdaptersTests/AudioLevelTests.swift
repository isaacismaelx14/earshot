import AVFoundation
import Foundation
import Testing
@testable import MeetingAdapters

@Suite("AudioFileInfo.level")
struct AudioLevelTests {
    /// One second of silence, then one second of a 0.1 amplitude tone (-23 dB RMS).
    func makeFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("level-\(UUID()).wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32_000)!
        buffer.frameLength = 32_000
        let samples = buffer.floatChannelData![0]
        for i in 0..<32_000 {
            samples[i] = i < 16_000 ? 0 : 0.1 * sinf(Float(i) * 2 * .pi * 440 / 16_000)
        }
        try file.write(from: buffer)
        return url
    }

    @Test func measuresTheLevelOfASpan() throws {
        let url = try makeFile()
        defer { try? FileManager.default.removeItem(at: url) }

        let silent = try #require(try AudioFileInfo.levelDB(url, from: 0, to: 1))
        let tone = try #require(try AudioFileInfo.levelDB(url, from: 1, to: 2))

        #expect(silent == -.infinity)
        #expect(abs(tone - -23) < 1)
    }

    @Test func clampsSpansPastTheEnd() throws {
        let url = try makeFile()
        defer { try? FileManager.default.removeItem(at: url) }

        let tone = try #require(try AudioFileInfo.levelDB(url, from: 1, to: 30))
        #expect(abs(tone - -23) < 1)
        #expect(try AudioFileInfo.levelDB(url, from: 5, to: 6) == nil)
    }
}
