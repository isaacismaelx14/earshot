import AppKit
import SwiftUI

/// Owns Earshot's windows, built in AppKit so closing one really frees it:
/// - The main window is created fresh each time. As a SwiftUI `Window` scene, closing only hid
///   it, and showing it again left the sidebar and the meeting blank.
/// - The mini recorder is a fixed-size panel. Sized by SwiftUI, dragging it between displays
///   with different scales made it resize mid-drag and jump away from the pointer.
/// Only one of the main window and the mini recorder is open at a time.
@MainActor
final class WindowRouter: NSObject, NSWindowDelegate {
    static let shared = WindowRouter()

    /// Set at launch, before any window opens.
    var model: AppModel!

    private var library: NSWindow?
    private var panel: NSPanel?
    private var onboarding: NSWindow?

    static let miniRecorderSize = NSSize(width: 440, height: 600)

    func showLibrary() {
        let window = library ?? makeLibrary()
        library = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        panel?.close()
    }

    func showMiniRecorder() {
        let panel = panel ?? makePanel()
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        library?.close()
    }

    func showOnboarding() {
        let window = onboarding ?? makeOnboarding()
        onboarding = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func closeOnboarding() {
        onboarding?.close()
    }

    func windowWillClose(_ notification: Notification) {
        // Dropping the window frees its views; the next show builds a new one.
        guard let window = notification.object as? NSWindow else { return }
        if window === library { library = nil }
        if window === onboarding { onboarding = nil }
    }

    // MARK: Building

    private func makeLibrary() -> NSWindow {
        let hosting = NSHostingController(rootView: LibraryView().environment(model))
        hosting.sizingOptions = [.minSize]
        hosting.sceneBridgingOptions = [.toolbars, .title]
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.title = "Earshot"
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = NSSize(width: 760, height: 540)
        if !window.setFrameUsingName("EarshotMain") {
            window.setContentSize(NSSize(width: 960, height: 640))
            window.center()
        }
        window.setFrameAutosaveName("EarshotMain")
        return window
    }

    private func makePanel() -> NSPanel {
        let hosting = NSHostingController(rootView: RecordView().environment(model))
        // The panel keeps its size; SwiftUI must not resize it (that is what broke dragging).
        hosting.sizingOptions = []

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.miniRecorderSize),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.contentViewController = hosting
        panel.setContentSize(Self.miniRecorderSize)
        panel.title = "Mini Recorder"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.fullScreenAuxiliary]
        if !panel.setFrameUsingName("MiniRecorder") { panel.center() }
        panel.setFrameAutosaveName("MiniRecorder")
        return panel
    }

    private func makeOnboarding() -> NSWindow {
        let hosting = NSHostingController(rootView: OnboardingView().environment(model))
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.title = "Welcome to Earshot"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }
}
