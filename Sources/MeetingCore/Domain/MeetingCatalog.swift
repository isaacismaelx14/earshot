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

/// Naming and ordering rules for session folders (`yyyy-MM-dd_HH-mm`, or with seconds
/// when another recording already started in that minute).
public enum MeetingCatalog {
    static let folderFormat = "yyyy-MM-dd_HH-mm"
    static let folderFormatWithSeconds = "yyyy-MM-dd_HH-mm-ss"

    public static func folderName(for date: Date, timeZone: TimeZone = .current) -> String {
        formatter(folderFormat, timeZone).string(from: date)
    }

    /// A folder name that is not in `taken`, so a new recording never overwrites another one.
    public static func folderName(for date: Date, avoiding taken: Set<String>, timeZone: TimeZone = .current) -> String {
        let short = folderName(for: date, timeZone: timeZone)
        guard taken.contains(short) else { return short }
        let precise = formatter(folderFormatWithSeconds, timeZone).string(from: date)
        var name = precise
        var counter = 2
        while taken.contains(name) {
            name = "\(precise)-\(counter)"
            counter += 1
        }
        return name
    }

    public static func date(fromFolderName name: String, timeZone: TimeZone = .current) -> Date? {
        formatter(folderFormatWithSeconds, timeZone).date(from: name) ?? formatter(folderFormat, timeZone).date(from: name)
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

    private static func formatter(_ format: String, _ timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }
}
