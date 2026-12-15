import Foundation
import MeetingCore
import WhisperKit

/// Local speech-to-text with WhisperKit (Whisper on CoreML / Neural Engine).
public actor WhisperKitTranscriber: Transcriber {
    private let model: String?
    private let language: String?
    private var pipeline: WhisperKit?

    /// Remembers where the model was downloaded, so later launches load it from disk
    /// instead of asking Hugging Face for updates every time.
    private static let modelFolderKey = "whisperKitModelFolder"

    /// - Parameters:
    ///   - model: WhisperKit model name (e.g. "large-v3-v20240930_626MB"). `nil` lets WhisperKit pick the best one for this Mac.
    ///   - language: ISO code like "es". `nil` auto-detects per file.
    public init(model: String? = nil, language: String? = nil) {
        self.model = model
        self.language = language
    }

    /// Whether the model is already on this Mac, so using it won't start a download.
    public var isModelDownloaded: Bool { cachedModelFolder() != nil }

    /// The language spoken in a few seconds of 16 kHz mono audio, as an ISO code.
    public func detectLanguage(of samples: [Float]) async throws -> String {
        try await loadPipeline().detectLangauge(audioArray: samples).language
    }

    /// Downloads (the first time) and loads the model ahead of the first transcription.
    public func prepare() async throws {
        _ = try await loadPipeline()
    }

    public func transcribe(_ url: URL) async throws -> [TimedText] {
        guard try AudioFileInfo.frameCount(url) > 0, try !AudioFileInfo.isSilent(url) else { return [] }
        let pipe = try await loadPipeline()
        let options = Self.decodingOptions(language: language)
        let results = try await pipe.transcribe(audioPath: url.path, decodeOptions: options)
        let segments = results
            .flatMap(\.segments)
            // Whisper's own no-speech rule: likely silence and low confidence → hallucination.
            .filter { !($0.noSpeechProb > 0.6 && $0.avgLogprob < -1.0) }
            .map { TimedText(start: Double($0.start), end: Double($0.end), text: $0.text) }
        // The rule above misses most invented lines; the audio level doesn't.
        return SilentSegmentFilter.keepingSpeech(segments) { segment in
            (try? AudioFileInfo.levelDB(url, from: segment.start, to: segment.end)) ?? nil
        }
    }

    /// With no language, WhisperKit only detects one when asked; otherwise it prefills English
    /// and Spanish speech comes out translated.
    static func decodingOptions(language: String?) -> DecodingOptions {
        DecodingOptions(
            language: language, detectLanguage: language == nil, skipSpecialTokens: true, chunkingStrategy: .vad
        )
    }

    /// Models go to Application Support: WhisperKit's default, ~/Documents, makes macOS ask for
    /// access to the Documents folder.
    static func downloadConfig(model: String?) -> WhisperKitConfig {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return WhisperKitConfig(model: model, downloadBase: support.appendingPathComponent("Earshot/Models"))
    }

    private func loadPipeline() async throws -> WhisperKit {
        if let pipeline { return pipeline }

        let loaded: WhisperKit
        if let cached = cachedModelFolder() {
            loaded = try await WhisperKit(WhisperKitConfig(modelFolder: cached.path, download: false))
        } else {
            loaded = try await WhisperKit(Self.downloadConfig(model: model))
            rememberModelFolder(loaded.modelFolder)
        }
        pipeline = loaded
        return loaded
    }

    /// Only reused when no specific model was requested, so `--model` still picks a different one.
    private func cachedModelFolder() -> URL? {
        guard model == nil,
              let path = UserDefaults.standard.string(forKey: Self.modelFolderKey),
              FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    private func rememberModelFolder(_ folder: URL?) {
        guard model == nil, let folder else { return }
        UserDefaults.standard.set(folder.path, forKey: Self.modelFolderKey)
    }
}
