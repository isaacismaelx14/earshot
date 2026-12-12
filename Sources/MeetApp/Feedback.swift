import AppKit

/// Opens a prefilled GitHub issue in the browser. Nothing is sent until the user submits it there,
/// and no audio or transcript text is included.
enum Feedback {
    enum Kind {
        case bug, idea, transcription
    }

    private static let repository = URL(string: "https://github.com/isaacismaelx14/earshot/issues/new")!

    static func open(_ kind: Kind) {
        NSWorkspace.shared.open(url(for: kind))
    }

    static func url(for kind: Kind) -> URL {
        var items: [URLQueryItem]
        switch kind {
        case .idea:
            items = [URLQueryItem(name: "template", value: "feature_request.yml")]
        case .bug:
            items = [URLQueryItem(name: "template", value: "bug_report.yml")] + environment
        case .transcription:
            items = [
                URLQueryItem(name: "template", value: "bug_report.yml"),
                URLQueryItem(name: "title", value: "Transcription: "),
                URLQueryItem(name: "what", value: "Language spoken: \nWhat the transcript got wrong: "),
            ] + environment
        }
        var components = URLComponents(url: repository, resolvingAgainstBaseURL: false)!
        components.queryItems = items
        return components.url!
    }

    private static var environment: [URLQueryItem] {
        let version = AppVersion.current
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return [
            URLQueryItem(name: "version", value: version),
            URLQueryItem(name: "macos", value: "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"),
        ]
    }
}
