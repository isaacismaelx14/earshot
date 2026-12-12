/// A place an app sends its sound to.
public struct OutputDestination: Equatable, Sendable {
    public let name: String
    /// True only for the Mac's own speakers (not its headphone jack, a display or Bluetooth).
    public let isBuiltInSpeakers: Bool

    public init(name: String, isBuiltInSpeakers: Bool) {
        self.name = name
        self.isBuiltInSpeakers = isBuiltInSpeakers
    }
}

/// An app that is producing sound right now, and where it sends it.
public struct AppOutput: Equatable, Sendable {
    public let app: String
    /// Empty when the system doesn't say: the app then follows the default output.
    public let destinations: [OutputDestination]

    public init(app: String, destinations: [OutputDestination]) {
        self.app = app
        self.destinations = destinations
    }
}

/// Decides whether the meeting sound comes out of the Mac's own speakers.
///
/// Apps choose their own output (Teams can use the speakers while the system default is a
/// headset), so the apps that are playing decide; the default output only settles it when none
/// of them says.
public enum SoundRouting {
    public static func playsOnBuiltInSpeakers(apps: [AppOutput], defaultOutputIsBuiltInSpeakers: Bool) -> Bool {
        let known = apps.filter { !$0.destinations.isEmpty }
        if known.contains(where: { app in app.destinations.contains { !$0.isBuiltInSpeakers } }) { return false }
        if !known.isEmpty { return true }
        return defaultOutputIsBuiltInSpeakers
    }
}
