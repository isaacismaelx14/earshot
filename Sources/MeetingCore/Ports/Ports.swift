import Foundation

/// Speech-to-text over an audio file.
public protocol Transcriber: Sendable {
    func transcribe(_ url: URL) async throws -> [TimedText]
}

/// Who-spoke-when over an audio file.
public protocol Diarizer: Sendable {
    func diarize(_ url: URL) async throws -> Diarization
}

/// Persistent store of enrolled voices.
public protocol VoiceprintStore: Sendable {
    func all() throws -> [Voiceprint]
    func save(_ voiceprint: Voiceprint) throws
    /// Replaces every saved voice, for edits made in Settings.
    func replaceAll(with voiceprints: [Voiceprint]) throws
}

/// Captures one audio source into a file until stopped.
public protocol AudioRecorder: AnyObject {
    func start(writingTo url: URL) throws
    func stop()
}
