import Foundation
import Sparkle

/// Checks GitHub releases for new versions and installs them with Sparkle.
/// Updates download in the background and install when Earshot quits; a relaunch never cuts a recording short.
@MainActor
final class Updater: NSObject, SPUUpdaterDelegate {
    private var controller: SPUStandardUpdaterController?
    private var pendingRelaunch: (() -> Void)?
    var isRecording: () -> Bool = { false }

    var canCheckForUpdates: Bool { controller?.updater.canCheckForUpdates ?? false }

    func start() {
        // `swift run` has no app bundle, so there is no feed URL or public key to check against.
        guard controller == nil, Bundle.main.bundleURL.pathExtension == "app" else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// Call when a recording ends, so an update the user already accepted can relaunch the app.
    func recordingDidFinish() {
        let relaunch = pendingRelaunch
        pendingRelaunch = nil
        relaunch?()
    }

    // Sparkle calls its delegate on the main thread.
    func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock installHandler: @escaping () -> Void
    ) -> Bool {
        guard isRecording() else { return false }
        pendingRelaunch = installHandler
        return true
    }
}
