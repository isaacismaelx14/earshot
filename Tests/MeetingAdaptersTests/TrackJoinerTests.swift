import AVFoundation
import Foundation
import Testing
@testable import MeetingAdapters

@Suite("TrackJoiner")
struct TrackJoinerTests {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("joiner-\(UUID())")

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// Writes `seconds` of a constant `value`, like the recorders do (float32 WAV).
    func track(_ name: String, seconds: Double, sampleRate: Double, channels: AVAudioChannelCount, value: Float) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let frames = AVAudioFrameCount(seconds * sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for channel in 0..<Int(channels) {
            for i in 0..<Int(frames) { buffer.floatChannelData![channel][i] = value }
        }
        try file.write(from: buffer)
        return url
    }

    func samples(_ url: URL) throws -> (rate: Double, values: [Float]) {
        let file = try AVAudioFile(forReading: url)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)!
        var values: [Float] = []
        // A single read may return fewer frames than asked for, so read until the end.
        while file.framePosition < file.length {
            try file.read(into: buffer)
            guard buffer.frameLength > 0 else { break }
            values += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        }
        return (file.processingFormat.sampleRate, values)
    }

    @Test func appendsTheLaterTrackAfterSilencePadding() throws {
        let earlier = try track("a.wav", seconds: 1, sampleRate: 48_000, channels: 2, value: 0.25)
        let later = try track("b.wav", seconds: 0.5, sampleRate: 48_000, channels: 2, value: 0.5)

        try TrackJoiner.append(later, to: earlier, startingAt: 1.5)

        let (rate, values) = try samples(earlier)
        #expect(rate == 48_000)
        #expect(values.count == 96_000)
        #expect(values[1_000] == 0.25)
        #expect(values[60_000] == 0)  // padding
        #expect(values[90_000] == 0.5)
    }

    @Test func convertsALaterTrackRecordedWithAnotherDevice() throws {
        let earlier = try track("a.wav", seconds: 1, sampleRate: 48_000, channels: 2, value: 0.25)
        let later = try track("b.wav", seconds: 1, sampleRate: 16_000, channels: 1, value: 0.5)

        try TrackJoiner.append(later, to: earlier, startingAt: 1)

        let (rate, values) = try samples(earlier)
        #expect(rate == 48_000)
        #expect(abs(values.count - 96_000) < 100)
        #expect(abs(values[80_000] - 0.5) < 0.01)
    }

    @Test func usesTheLaterTrackWhenTheEarlierOneIsMissing() throws {
        let earlier = folder.appendingPathComponent("missing.wav")
        let later = try track("b.wav", seconds: 0.5, sampleRate: 16_000, channels: 1, value: 0.5)

        try TrackJoiner.append(later, to: earlier, startingAt: 1)

        let (_, values) = try samples(earlier)
        #expect(values.count == 24_000)
        #expect(values[100] == 0)
        #expect(values[20_000] == 0.5)
    }

    @Test func leavesTheEarlierTrackAloneWhenThereIsNothingToAppend() throws {
        let earlier = try track("a.wav", seconds: 1, sampleRate: 48_000, channels: 2, value: 0.25)

        try TrackJoiner.append(folder.appendingPathComponent("missing.wav"), to: earlier, startingAt: 3)

        #expect(try samples(earlier).values.count == 48_000)
    }
}
