import AVFoundation
import Foundation
import MeetingCore

/// Reads and writes the files of recorded sessions under a root folder (~/Meetings by default,
/// or the `meetingsRoot` user default, e.g. `-meetingsRoot /path` as a launch argument).
public struct SessionFiles: Sendable {
    public let root: URL

    public init(root: URL = SessionFiles.defaultRoot) {
        self.root = root
    }

    public static let rootDefaultsKey = "meetingsRoot"

    public static var defaultRoot: URL {
        resolveRoot(defaults: .standard, home: FileManager.default.homeDirectoryForCurrentUser)
    }

    static func resolveRoot(defaults: UserDefaults, home: URL) -> URL {
        if let override = defaults.string(forKey: rootDefaultsKey)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !override.isEmpty {
            return URL(fileURLWithPath: NSString(string: override).expandingTildeInPath, isDirectory: true)
        }
        return home.appendingPathComponent("Meetings")
    }

    public func newSession(startingAt date: Date = Date()) -> RecordingSession {
        let taken = Set((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
        return RecordingSession(directory: root.appendingPathComponent(MeetingCatalog.folderName(for: date, avoiding: taken)))
    }

    public func library() throws -> [MeetingEntry] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return [] }
        let folders = try fm.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles
        )
        .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
        .map { directory in
            let session = RecordingSession(directory: directory)
            return MeetingFolder(directory: directory, hasTranscript: transcript(of: session) != nil, details: details(of: session))
        }
        return MeetingCatalog.entries(from: folders)
    }

    /// Recovers tracks whose recording was cut off before the file was closed. Never call it on a
    /// session that is still recording. Returns whether any track was repaired.
    @discardableResult
    public func repairTracks(of session: RecordingSession) -> Bool {
        let repaired = [session.microphoneTrack, session.systemTrack].map { (try? WavRepair.repairIfNeeded($0)) ?? false }
        return repaired.contains(true)
    }

    public func save(
        _ document: TranscriptDocument, unknownSpeakers: [String: [Float]], in session: RecordingSession
    ) throws {
        try save(document, in: session)
        try JSONEncoder().encode(unknownSpeakers).write(to: session.unknownSpeakers, options: .atomic)
    }

    /// Writes the editable JSON and the readable markdown, keeping them in step.
    public func save(_ document: TranscriptDocument, in session: RecordingSession) throws {
        try JSONEncoder().encode(document).write(to: session.transcriptData, options: .atomic)
        try TranscriptFormatter.markdown(document.utterances)
            .write(to: session.transcript, atomically: true, encoding: .utf8)
    }

    /// The structured transcript; meetings transcribed before it existed are parsed from markdown.
    public func document(of session: RecordingSession, me: String) -> TranscriptDocument? {
        if let data = try? Data(contentsOf: session.transcriptData),
           let document = try? JSONDecoder().decode(TranscriptDocument.self, from: data) {
            return document
        }
        return transcript(of: session).map { TranscriptDocument.parse(markdown: $0, me: me) }
    }

    /// Drops a voice from the "who is this?" list once it has been named or merged.
    public func forgetUnknownSpeaker(_ id: String, in session: RecordingSession) throws {
        var unknown = unknownSpeakers(of: session)
        guard unknown.removeValue(forKey: id) != nil else { return }
        try JSONEncoder().encode(unknown).write(to: session.unknownSpeakers, options: .atomic)
    }

    public func details(of session: RecordingSession) -> MeetingDetails {
        guard let data = try? Data(contentsOf: session.details) else { return MeetingDetails() }
        return (try? JSONDecoder().decode(MeetingDetails.self, from: data)) ?? MeetingDetails()
    }

    public func save(_ details: MeetingDetails, in session: RecordingSession) throws {
        try FileManager.default.createDirectory(at: session.directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(details).write(to: session.details, options: .atomic)
    }

    /// Appends `later`'s audio to `earlier` (both tracks start the second part in sync), drops
    /// `earlier`'s now outdated transcript and moves `later`'s folder to the Trash.
    public func merge(_ later: RecordingSession, into earlier: RecordingSession) throws {
        repairTracks(of: earlier)
        repairTracks(of: later)
        let offset = duration(of: earlier) ?? 0
        try TrackJoiner.append(later.microphoneTrack, to: earlier.microphoneTrack, startingAt: offset)
        try TrackJoiner.append(later.systemTrack, to: earlier.systemTrack, startingAt: offset)

        let kept = details(of: earlier), added = details(of: later)
        try save(MeetingDetails(title: kept.title ?? added.title, language: kept.language ?? added.language), in: earlier)
        for outdated in [earlier.transcript, earlier.transcriptData, earlier.unknownSpeakers] {
            try? FileManager.default.removeItem(at: outdated)
        }
        try FileManager.default.trashItem(at: later.directory, resultingItemURL: nil)
    }

    /// Length of the longer track, in seconds.
    public func duration(of session: RecordingSession) -> TimeInterval? {
        [session.microphoneTrack, session.systemTrack]
            .compactMap { try? AVAudioFile(forReading: $0) }
            .map { Double($0.length) / $0.fileFormat.sampleRate }
            .max()
    }

    /// `nil` when missing or empty: an empty file means the transcription found nothing to write.
    public func transcript(of session: RecordingSession) -> String? {
        guard let text = try? String(contentsOf: session.transcript, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return text
    }

    public func unknownSpeakers(of session: RecordingSession) -> [String: [Float]] {
        guard let data = try? Data(contentsOf: session.unknownSpeakers) else { return [:] }
        return (try? JSONDecoder().decode([String: [Float]].self, from: data)) ?? [:]
    }
}
