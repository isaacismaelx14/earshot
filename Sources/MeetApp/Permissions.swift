import AppKit
import AVFoundation
import MeetingAdapters

/// The macOS permissions Earshot needs, asked for together during onboarding.
@MainActor
@Observable
final class Permissions {
    enum State: Equatable { case notAsked, granted, denied, asked }

    private(set) var microphone: State = Permissions.microphoneState()
    /// macOS has no public way to read this one, so it only tracks whether Earshot asked.
    private(set) var meetingAudio: State =
        UserDefaults.standard.bool(forKey: "askedMeetingAudio") ? .asked : .notAsked

    var allAsked: Bool { microphone != .notAsked && meetingAudio != .notAsked }

    func requestAll() async {
        await requestMicrophone()
        await requestMeetingAudio()
    }

    func requestMicrophone() async {
        if microphone == .notAsked { _ = await AVCaptureDevice.requestAccess(for: .audio) }
        microphone = Self.microphoneState()
    }

    /// Records the Mac's audio for a moment, which makes macOS show its permission prompt now
    /// instead of during the first meeting. The test file is deleted right away.
    func requestMeetingAudio() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("earshot-permission-\(UUID()).wav")
        let recorder = SystemAudioRecorder()
        if (try? recorder.start(writingTo: url)) != nil {
            try? await Task.sleep(for: .seconds(1))
            recorder.stop()
        }
        try? FileManager.default.removeItem(at: url)
        UserDefaults.standard.set(true, forKey: "askedMeetingAudio")
        meetingAudio = .asked
    }

    func refresh() { microphone = Self.microphoneState() }

    static func openMicrophoneSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    }

    static func openMeetingAudioSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")
    }

    private static func open(_ link: String) {
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }

    private static func microphoneState() -> State {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .granted
        case .notDetermined: .notAsked
        default: .denied
        }
    }
}
