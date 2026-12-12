/// Decides which input device to record from.
public enum MicrophoneSelection {
    /// - Returns: the saved device UID if it is still connected; `nil` means "use the system default".
    public static func resolve(saved: String?, connected: [String]) -> String? {
        guard let saved, !saved.isEmpty, connected.contains(saved) else { return nil }
        return saved
    }
}
