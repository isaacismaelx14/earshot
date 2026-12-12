import FluidAudio
import Foundation
import MeetingCore

/// Fast on-device ASR for live captions: Parakeet TDT v3 via FluidAudio (25 European languages).
public actor ParakeetLiveTranscriber: LiveTranscriber {
    private let language: Language?
    private var manager: AsrManager?

    /// - Parameter languageCode: ISO code like "es"; `nil` lets the model auto-detect.
    public init(languageCode: String?) {
        language = languageCode.flatMap(Language.init(rawValue:))
    }

    /// Loads the model up front (downloads it the first time) so the first chunk isn't delayed.
    public func prepare() async throws {
        _ = try await loadManager()
    }

    public func transcribe(_ samples: [Float]) async throws -> String {
        let manager = try await loadManager()
        var state = TdtDecoderState.make()  // Chunks are independent: fresh decoder state each time.
        return try await manager.transcribe(samples, decoderState: &state, language: language).text
    }

    private func loadManager() async throws -> AsrManager {
        if let manager { return manager }
        let models = try await AsrModels.downloadAndLoad(version: .v3)
        let loaded = AsrManager()
        try await loaded.loadModels(models)
        manager = loaded
        return loaded
    }
}
