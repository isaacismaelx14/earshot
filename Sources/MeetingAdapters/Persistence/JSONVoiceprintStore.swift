import Foundation
import MeetingCore

/// Stores enrolled voices as a JSON file. Saving a name again replaces its previous voiceprint.
public final class JSONVoiceprintStore: VoiceprintStore, @unchecked Sendable {
    private let url: URL
    private let lock = NSLock()

    public init(url: URL = JSONVoiceprintStore.defaultURL) {
        self.url = url
    }

    public static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MeetingTranscriber/voiceprints.json")
    }

    public func all() throws -> [Voiceprint] {
        lock.lock(); defer { lock.unlock() }
        return try read()
    }

    public func save(_ voiceprint: Voiceprint) throws {
        lock.lock(); defer { lock.unlock() }
        try write(try read().filter { $0.name != voiceprint.name } + [voiceprint])
    }

    public func replaceAll(with voiceprints: [Voiceprint]) throws {
        lock.lock(); defer { lock.unlock() }
        try write(voiceprints)
    }

    private func write(_ voiceprints: [Voiceprint]) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try JSONEncoder().encode(voiceprints).write(to: url, options: .atomic)
    }

    private func read() throws -> [Voiceprint] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([Voiceprint].self, from: Data(contentsOf: url))
    }
}
