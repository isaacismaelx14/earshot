import AVFoundation
import Observation

/// Plays one stretch of a recorded track at a time, e.g. a single transcript line.
@MainActor
@Observable
final class SegmentPlayer {
    /// Identifies what is playing (a line index), so the UI can highlight it.
    private(set) var playingID: Int?

    @ObservationIgnored private var player: AVPlayer?
    @ObservationIgnored private var loadedURL: URL?
    @ObservationIgnored private var boundaryObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?

    func toggle(_ id: Int, url: URL, from start: Double, to end: Double) {
        if playingID == id {
            stop()
        } else {
            play(id, url: url, from: start, to: end)
        }
    }

    func play(_ id: Int, url: URL, from start: Double, to end: Double) {
        stop()
        let player = player(for: url)
        playingID = id

        // AVPlayer streams from disk, so hour-long WAVs (1 GB+) start instantly.
        boundaryObserver = player.addBoundaryTimeObserver(
            forTimes: [NSValue(time: CMTime(seconds: end, preferredTimescale: 600))], queue: .main
        ) { [weak self] in
            MainActor.assumeIsolated { self?.stop() }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        player.seek(
            to: CMTime(seconds: max(0, start - 0.15), preferredTimescale: 600),
            toleranceBefore: .zero, toleranceAfter: .zero
        ) { _ in
            player.play()
        }
    }

    func stop() {
        player?.pause()
        if let boundaryObserver { player?.removeTimeObserver(boundaryObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        boundaryObserver = nil
        endObserver = nil
        playingID = nil
    }

    private func player(for url: URL) -> AVPlayer {
        if let player, loadedURL == url { return player }
        let player = AVPlayer(url: url)
        self.player = player
        loadedURL = url
        return player
    }
}
