import Foundation

/// The running app's version, as shown in the UI and sent with feedback.
enum AppVersion {
    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    static var label: String { "Earshot \(current)" }
}
