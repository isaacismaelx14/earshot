import Foundation
import Testing
@testable import MeetingAdapters

@Suite("WavRepair")
struct WavRepairTests {
    /// Header shaped like AVAudioFile's: RIFF, JUNK, fmt (float32 stereo 48 kHz), FLLR padding, data.
    func header(riffSize: UInt32, dataSize: UInt32) -> [UInt8] {
        var bytes: [UInt8] = []
        func ascii(_ s: String) { bytes += Array(s.utf8) }
        func u32(_ v: UInt32) { bytes += withUnsafeBytes(of: v.littleEndian, Array.init) }
        func u16(_ v: UInt16) { bytes += withUnsafeBytes(of: v.littleEndian, Array.init) }

        ascii("RIFF"); u32(riffSize); ascii("WAVE")
        ascii("JUNK"); u32(28); bytes += Array(repeating: 0, count: 28)
        ascii("fmt "); u32(16); u16(3); u16(2); u32(48_000); u32(384_000); u16(8); u16(32)
        ascii("FLLR"); u32(4008); bytes += Array(repeating: 0, count: 4008)
        ascii("data"); u32(dataSize)
        return bytes
    }

    @Test func patchesSizesOfARecordingThatWasNeverClosed() throws {
        let patches = try #require(WavRepair.patches(for: header(riffSize: 4088, dataSize: 0), fileSize: 4096 + 800))
        #expect(patches == [
            WavRepair.Patch(offset: 4, value: 4088 + 800),
            WavRepair.Patch(offset: 4092, value: 800),
        ])
    }

    @Test func dropsATrailingPartialFrame() throws {
        let patches = try #require(WavRepair.patches(for: header(riffSize: 4088, dataSize: 0), fileSize: 4096 + 805))
        #expect(patches.last == WavRepair.Patch(offset: 4092, value: 800))
    }

    @Test func leavesHealthyFilesAlone() {
        #expect(WavRepair.patches(for: header(riffSize: 4088 + 800, dataSize: 800), fileSize: 4096 + 800) == nil)
    }

    @Test func leavesEmptyRecordingsAlone() {
        #expect(WavRepair.patches(for: header(riffSize: 4088, dataSize: 0), fileSize: 4096) == nil)
    }

    @Test func ignoresFilesThatAreNotWav() {
        #expect(WavRepair.patches(for: Array("not a wav file at all".utf8), fileSize: 5000) == nil)
    }

    @Test func repairsAFileOnDiskSoItBecomesReadable() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let audio = [UInt8](repeating: 0, count: 8 * 48_000)  // 1 s of float32 stereo silence
        try Data(header(riffSize: 4088, dataSize: 0) + audio).write(to: url)

        #expect(try WavRepair.repairIfNeeded(url))
        #expect(try AudioFileInfo.frameCount(url) == 48_000)
        #expect(try WavRepair.repairIfNeeded(url) == false)
    }
}
