import AppKit
import SwiftUI

@main
struct MeetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // The windows are AppKit's (see WindowRouter); SwiftUI only runs the menu bar extra,
        // Settings and the menus.
        MenuBarExtra {
            MenuContentView()
                .environment(appDelegate.model)
        } label: {
            MenuBarLabel(model: appDelegate.model) { recording in
                if !recording { appDelegate.updater.recordingDidFinish() }
            }
        }
        .menuBarExtraStyle(.window)
        .commands {
            RecordCommands(model: appDelegate.model)
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { appDelegate.updater.checkForUpdates() }
            }
            CommandGroup(replacing: .help) {
                Button("Welcome & Tour…") { WindowRouter.shared.showOnboarding() }
                Divider()
                Button("Report a Bug…") { Feedback.open(.bug) }
                Button("Report a Transcription Problem…") { Feedback.open(.transcription) }
                Button("Suggest an Idea…") { Feedback.open(.idea) }
            }
        }

        Settings {
            SettingsView()
                .environment(appDelegate.model)
        }
    }
}

/// The menu bar icon. It lives as long as the app, so it hears every recording end.
private struct MenuBarLabel: View {
    let model: AppModel
    let recordingChanged: (Bool) -> Void

    var body: some View {
        Group {
            if model.isRecording {
                Image(systemName: "record.circle.fill")
            } else if let icon = NSImage(named: "EarshotMenuBarTemplate") {
                // Loaded from the bundle's Resources; the @2x file is picked up automatically.
                Image(nsImage: icon.asTemplate)
            } else {
                Image(systemName: "waveform")  // Running unbundled (swift run).
            }
        }
        .onChange(of: model.isRecording) { _, recording in recordingChanged(recording) }
    }
}

/// One ⌘R for the whole app: shows the record screen, or stops the recording in progress.
struct RecordCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(model.isRecording ? "Stop Recording" : "New Recording") {
                if model.isRecording {
                    Task { await model.toggleRecording() }
                } else {
                    model.showHome()
                    WindowRouter.shared.showLibrary()
                }
            }
            .keyboardShortcut("r")
            Button("Switch to Mini Recorder") { WindowRouter.shared.showMiniRecorder() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
        }
    }
}

/// Makes quitting safe while recording: ⌘Q, logout and `kill` all close the audio files first.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    let updater = Updater()
    private var terminationSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            updater.isRecording = { [weak self] in self?.model.isRecording ?? false }
            updater.start()
            WindowRouter.shared.model = model
            WindowRouter.shared.showLibrary()
            if !UserDefaults.standard.bool(forKey: OnboardingView.completedKey) {
                WindowRouter.shared.showOnboarding()
            }
        }
        // SIGTERM would otherwise end the process immediately, leaving WAV headers unfinished.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        terminationSignal = source
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { model.finishRecordingBeforeQuit() }
    }

    /// Clicking the Dock icon with no window open brings the main window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainActor.assumeIsolated { WindowRouter.shared.showLibrary() } }
        return true
    }
}

private extension NSImage {
    var asTemplate: NSImage {
        isTemplate = true
        return self
    }
}
