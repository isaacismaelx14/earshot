import Foundation

/// A session folder as found on disk.
public struct MeetingFolder: Sendable {
    public let directory: URL
    public let hasTranscript: Bool
    public let details: MeetingDetails

    public init(directory: URL, hasTranscript: Bool, details: MeetingDetails = MeetingDetails()) {
        self.directory = directory
        self.hasTranscript = hasTranscript
        self.details = details
    }
}

/// A meeting as shown in the library.
public struct MeetingEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let directory: URL
    public let date: Date?
    public let hasTranscript: Bool
    public let details: MeetingDetails

    public var session: RecordingSession { RecordingSession(directory: directory) }
}

/// Naming and ordering rules for session folders (`yyyy-MM-dd_HH-mm`).
public enum MeetingCatalog {
    static let folderFormat = "yyyy-MM-dd_HH-mm"

    public static func folderName(for date: Date, timeZone: TimeZone = .current) -> String {
        formatter(timeZone).string(from: date)
    }

    public static func date(fromFolderName name: String, timeZone: TimeZone = .current) -> Date? {
        formatter(timeZone).date(from: name)
    }

    /// Newest first; folders that don't follow the naming scheme go last, by name.
    public static func entries(from folders: [MeetingFolder], timeZone: TimeZone = .current) -> [MeetingEntry] {
        folders
            .map { folder in
                let name = folder.directory.lastPathComponent
                return MeetingEntry(
                    id: name,
                    directory: folder.directory,
                    date: date(fromFolderName: name, timeZone: timeZone),
                    hasTranscript: folder.hasTranscript,
                    details: folder.details
                )
            }
            .sorted { lhs, rhs in
                switch (lhs.date, rhs.date) {
                case let (l?, r?): l > r
                case (_?, nil): true
                case (nil, _?): false
                case (nil, nil): lhs.id < rhs.id
                }
            }
    }

    private static func formatter(_ timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = folderFormat
        return formatter
    }
}
