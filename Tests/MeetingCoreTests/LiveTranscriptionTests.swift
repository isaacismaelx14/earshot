import Testing
@testable import MeetingCore

@Suite("LiveTranscription")
struct LiveTranscriptionTests {
    /// Returns the chunk length in samples, so tests can tell which chunk produced which line.
    struct CountingTranscriber: LiveTranscriber {
        func transcribe(_ samples: [Float]) async throws -> String { "\(samples.count)" }
    }

    struct FailingTranscriber: LiveTranscriber {
        struct Boom: Error {}
        func transcribe(_ samples: [Float]) async throws -> String { throw Boom() }
    }

    let policy = ChunkPolicy(sampleRate: 10, minSeconds: 2, maxSeconds: 5, silenceSeconds: 0.5, silenceThreshold: 0.1)
    let labels: [AudioTrack: String] = [.microphone: "Alex", .system: "Others"]

    func speech(_ seconds: Double) -> [Float] { Array(repeating: 0.5, count: Int(seconds * 10)) }
    func silence(_ seconds: Double) -> [Float] { Array(repeating: 0, count: Int(seconds * 10)) }

    @Test func transcribesCompletedChunksWithTheTrackLabel() async {
        let live = LiveTranscription(transcriber: CountingTranscriber(), policy: policy, labels: labels)
        live.ingest(speech(2.5) + silence(1), from: .microphone)

        #expect(await live.process())
        #expect(await live.lines == [Utterance(speaker: "Alex", start: 0, end: 2.7, text: "27")])
    }

    @Test func keepsTheRestBufferedForTheNextChunk() async {
        let live = LiveTranscription(transcriber: CountingTranscriber(), policy: policy, labels: labels)
        live.ingest(speech(2.5) + silence(1), from: .system)
        _ = await live.process()
        live.ingest(speech(1.5) + silence(1), from: .system)
        _ = await live.process()

        // Buffer is now 0.8 s of leftover silence + 1.5 s speech + 1 s silence: next cut at 2.5 s.
        // Same speaker back to back: merged into one line spanning both chunks.
        #expect(await live.lines == [Utterance(speaker: "Others", start: 0, end: 5.2, text: "27 25")])
    }

    @Test func interleavesTracksByTime() async {
        let live = LiveTranscription(transcriber: CountingTranscriber(), policy: policy, labels: labels)
        live.ingest(speech(2.5) + silence(1) + speech(2.5) + silence(1), from: .microphone)  // chunks at 0 s and 2.7 s
        live.ingest(silence(3) + speech(2) + silence(1), from: .system)  // silent 0–2.2 s skipped, chunk at 2.2 s
        _ = await live.process()

        #expect(await live.lines.map(\.speaker) == ["Alex", "Others", "Alex"])
        #expect(await live.lines.map(\.start) == [0, 2.2, 2.7])
    }

    @Test func skipsSilentChunksWithoutCallingTheModel() async {
        let live = LiveTranscription(transcriber: FailingTranscriber(), policy: policy, labels: labels)
        live.ingest(silence(6), from: .microphone)

        #expect(await live.process() == false)
        #expect(await live.lines.isEmpty)
    }

    @Test func dropsBlankResults() async {
        struct BlankTranscriber: LiveTranscriber {
            func transcribe(_ samples: [Float]) async throws -> String { "  " }
        }
        let live = LiveTranscription(transcriber: BlankTranscriber(), policy: policy, labels: labels)
        live.ingest(speech(6), from: .microphone)

        #expect(await live.process() == false)
    }

    @Test func aFailedChunkDoesNotStopLaterOnes() async {
        let live = LiveTranscription(transcriber: FailingTranscriber(), policy: policy, labels: labels)
        live.ingest(speech(6), from: .microphone)

        #expect(await live.process() == false)
        #expect(await live.failures == 1)
    }
}
