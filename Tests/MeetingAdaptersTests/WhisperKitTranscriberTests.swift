import Foundation
import Testing
import WhisperKit
@testable import MeetingAdapters

@Suite("WhisperKitTranscriber.decodingOptions")
struct WhisperKitTranscriberTests {
    @Test func noLanguageDetectsTheSpokenLanguage() {
        let options = WhisperKitTranscriber.decodingOptions(language: nil)
        // Without detection WhisperKit prefills English, so Spanish speech comes out translated.
        #expect(options.language == nil)
        #expect(options.detectLanguage)
    }

    @Test func aChosenLanguageIsUsedAsIs() {
        let options = WhisperKitTranscriber.decodingOptions(language: "es")
        #expect(options.language == "es")
        #expect(!options.detectLanguage)
    }

    @Test func transcribesRatherThanTranslates() {
        #expect(WhisperKitTranscriber.decodingOptions(language: nil).task == .transcribe)
    }
}

@Suite("WhisperKitTranscriber model storage")
struct WhisperKitModelStorageTests {
    @Test func modelsDownloadOutsideTheDocumentsFolder() throws {
        let base = try #require(WhisperKitTranscriber.downloadConfig(model: nil).downloadBase)
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        #expect(!base.path.hasPrefix(documents.path))
        #expect(base.path.contains("Application Support"))
    }
}
