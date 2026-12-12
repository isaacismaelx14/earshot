import AppKit
import SwiftUI

@main
struct MeetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        // First scene: SwiftUI opens it at launch, and clicking the Dock icon reopens it.
        Window("Earshot", id: WindowID.library) {
            LibraryView()
                .environment(model)
                .frame(minWidth: 760, minHeight: 540)
                .onAppear { appDelegate.model = model }
        }
        .defaultSize(width: 960, height: 640)
        .commands { RecordCommands(model: model) }

        Window("Record", id: WindowID.record) {
            RecordView()
                .environment(model)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultPosition(.center)

        // Quick access while in a call.
        MenuBarExtra {
            MenuContentView()
                .environment(model)
        } label: {
            if model.isRecording {
                Image(systemName: "record.circle.fill")
            } else if let icon = NSImage(named: "EarshotMenuBarTemplate") {
                // Loaded from the bundle's Resources; the @2x file is picked up automatically.
                Image(nsImage: icon.asTemplate)
            } else {
                Image(systemName: "waveform")  // Running unbundled (swift run).
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

enum WindowID {
    static let library = "library"
    static let record = "record"
}

/// One ⌘R for the whole app: shows the record screen, or stops the recording in progress.
struct RecordCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(model.isRecording ? "Stop Recording" : "New Recording") {
                if model.isRecording {
                    Task { await model.toggleRecording() }
                } else {
                    model.showHome()
                    openWindow(id: WindowID.library)
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            .keyboardShortcut("r")
        }
    }
}

/// Makes quitting safe while recording: ⌘Q, logout and `kill` all close the audio files first.
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?
    private var terminationSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SIGTERM would otherwise end the process immediately, leaving WAV headers unfinished.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        terminationSignal = source
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { model?.finishRecordingBeforeQuit() }
    }
}

private extension NSImage {
    var asTemplate: NSImage {
        isTemplate = true
        return self
    }
}
