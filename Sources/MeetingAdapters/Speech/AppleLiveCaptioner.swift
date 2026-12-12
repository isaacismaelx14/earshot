import AVFoundation
import CoreMedia
import Foundation
import MeetingCore
import Speech

/// Live captions with Apple's on-device SpeechAnalyzer: words appear as they're spoken and
/// get corrected in place, instead of waiting for a pause like chunked recognition.
@available(macOS 26.0, *)
public final class AppleLiveCaptioner: @unchecked Sendable {
    public enum CaptionerError: Error, CustomStringConvertible {
        case unsupportedLanguage(String)
        case noAudioFormat

        public var description: String {
            switch self {
            case .unsupportedLanguage(let code): "Live captions don't support “\(code)” on this Mac"
            case .noAudioFormat: "Live captions couldn't agree on an audio format"
            }
        }
    }

    private struct Stream {
        let analyzer: SpeechAnalyzer
        let input: AsyncStream<AnalyzerInput>.Continuation
        let results: Task<Void, Never>
    }

    /// The live feed's audio: 16 kHz mono float.
    private static let feedFormat = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!

    private let locale: Locale
    private let onUpdate: @Sendable (CaptionUpdate) -> Void
    private let lock = NSLock()
    private var streams: [AudioTrack: Stream] = [:]
    private var converter: AVAudioConverter?
    private var analyzerFormat: AVAudioFormat?

    /// - Parameter language: ISO code; empty or `nil` uses the Mac's language.
    public init(language: String?, onUpdate: @escaping @Sendable (CaptionUpdate) -> Void) {
        let code = language.flatMap { $0.isEmpty ? nil : $0 }
        locale = code.map(Locale.init(identifier:)) ?? Locale.current
        self.onUpdate = onUpdate
    }

    /// Downloads the language model the first time (managed by macOS, shared with other apps).
    public func prepare() async throws {
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw CaptionerError.unsupportedLanguage(locale.identifier)
        }
        let probe = Self.transcriber(supported)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [probe]) {
            try await request.downloadAndInstall()
        }
    }

    public func start() async throws {
        guard let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw CaptionerError.unsupportedLanguage(locale.identifier)
        }
        for track in AudioTrack.allCases {
            let transcriber = Self.transcriber(supported)
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(
                compatibleWith: [transcriber], considering: Self.feedFormat
            ) else { throw CaptionerError.noAudioFormat }

            let (inputs, continuation) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .unbounded)
            let analyzer = SpeechAnalyzer(modules: [transcriber])
            try await analyzer.prepareToAnalyze(in: format)
            try await analyzer.start(inputSequence: inputs)

            let onUpdate = self.onUpdate
            let results = Task {
                do {
                    for try await result in transcriber.results {
                        onUpdate(CaptionUpdate(
                            track: track,
                            start: result.range.start.seconds,
                            end: result.range.end.seconds,
                            text: String(result.text.characters),
                            isFinal: result.isFinal
                        ))
                    }
                } catch {}
            }

            lock.withLock {
                streams[track] = Stream(analyzer: analyzer, input: continuation, results: results)
                if analyzerFormat == nil {
                    analyzerFormat = format
                    converter = format == Self.feedFormat ? nil : AVAudioConverter(from: Self.feedFormat, to: format)
                }
            }
        }
    }

    /// Takes 16 kHz mono audio from the live feed. Safe to call from audio threads.
    public func ingest(_ samples: [Float], from track: AudioTrack) {
        lock.lock()
        let stream = streams[track]
        let converter = converter
        let format = analyzerFormat
        lock.unlock()
        guard let stream, let format, !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: Self.feedFormat, frameCapacity: AVAudioFrameCount(samples.count)) else { return }

        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }

        guard let converter else {
            stream.input.yield(AnalyzerInput(buffer: buffer))
            return
        }
        let ratio = format.sampleRate / Self.feedFormat.sampleRate
        guard let converted = AVAudioPCMBuffer(
            pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(samples.count) * ratio) + 32
        ) else { return }
        var consumed = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        if error == nil, converted.frameLength > 0 { stream.input.yield(AnalyzerInput(buffer: converted)) }
    }

    /// Flushes what's pending into final text, then stops.
    public func stop() async {
        let streams = lock.withLock {
            let current = self.streams
            self.streams = [:]
            return current
        }
        for stream in streams.values {
            stream.input.finish()
            try? await stream.analyzer.finalizeAndFinishThroughEndOfInput()
            stream.results.cancel()
        }
    }

    private static func transcriber(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults, .fastResults],
            attributeOptions: [.audioTimeRange]
        )
    }
}
