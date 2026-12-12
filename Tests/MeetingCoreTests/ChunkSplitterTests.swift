import Testing
@testable import MeetingCore

@Suite("ChunkSplitter")
struct ChunkSplitterTests {
    // 10 samples per second keeps the arrays readable.
    let policy = ChunkPolicy(sampleRate: 10, minSeconds: 2, maxSeconds: 5, silenceSeconds: 0.5, silenceThreshold: 0.1)

    func speech(_ seconds: Double) -> [Float] { Array(repeating: 0.5, count: Int(seconds * 10)) }
    func silence(_ seconds: Double) -> [Float] { Array(repeating: 0, count: Int(seconds * 10)) }

    @Test func waitsUntilTheMinimumLength() {
        #expect(ChunkSplitter.cutIndex(in: speech(1) + silence(0.5), policy: policy) == nil)
    }

    @Test func cutsInTheMiddleOfTheFirstPauseAfterTheMinimum() {
        let samples = speech(2.5) + silence(1) + speech(1)
        // Pause spans 25..<35; the first full 0.5 s window is 25..<30, cut at its middle.
        #expect(ChunkSplitter.cutIndex(in: samples, policy: policy) == 27)
    }

    @Test func ignoresPausesShorterThanTheSilenceWindow() {
        let samples = speech(2.5) + silence(0.3) + speech(1)
        #expect(ChunkSplitter.cutIndex(in: samples, policy: policy) == nil)
    }

    @Test func forcesACutAtTheMaximumWhenNobodyPauses() {
        #expect(ChunkSplitter.cutIndex(in: speech(6), policy: policy) == 50)
    }

    @Test func detectsSilentChunks() {
        #expect(ChunkSplitter.isSilent(silence(3), policy: policy))
        #expect(!ChunkSplitter.isSilent(silence(2) + speech(0.1), policy: policy))
    }
}
