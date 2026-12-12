import Foundation
import MeetingCore

/// Records both tracks of a meeting: microphone (you) and system audio (everyone else).
public final class MeetingRecorder {
    private var mic: MicrophoneRecorder
    private var system: SystemAudioRecorder

    /// - Parameters:
    ///   - microphoneUID: input device to record you from; `nil` uses the system default.
    ///   - onSamples: receives each track's audio as 16 kHz mono while recording, for live transcription.
    public init(
        microphoneUID: String? = nil,
        echoCancellation: Bool = false,
        onSamples: (@Sendable ([Float], AudioTrack) -> Void)? = nil
    ) {
        self.microphoneUID = microphoneUID
        self.echoCancellation = echoCancellation
        self.onSamples = onSamples
        (mic, system) = Self.recorders(microphoneUID, echoCancellation: echoCancellation, onSamples)
    }

    private let microphoneUID: String?
    private let echoCancellation: Bool
    private let onSamples: (@Sendable ([Float], AudioTrack) -> Void)?

    /// Whether the meeting is being played through Meet with echo cancellation on the microphone.
    public private(set) var isCancellingEcho = false
    /// Why echo cancellation couldn't start, when it was asked for and the recording fell back.
    public private(set) var echoCancellationError: Error?

    private static func recorders(
        _ microphoneUID: String?, echoCancellation: Bool, _ onSamples: (@Sendable ([Float], AudioTrack) -> Void)?
    ) -> (MicrophoneRecorder, SystemAudioRecorder) {
        (
            MicrophoneRecorder(deviceUID: microphoneUID, onSamples: route(onSamples, to: .microphone)),
            SystemAudioRecorder(forwardsAudio: echoCancellation, onSamples: route(onSamples, to: .system))
        )
    }

    private static func route(
        _ deliver: (@Sendable ([Float], AudioTrack) -> Void)?,
        to track: AudioTrack
    ) -> (@Sendable ([Float]) -> Void)? {
        guard let deliver else { return nil }
        return { samples in deliver(samples, track) }
    }

    public static func requestMicrophonePermission() async -> Bool {
        await MicrophoneRecorder.requestPermission()
    }

    public func start(_ session: RecordingSession) throws {
        try FileManager.default.createDirectory(at: session.directory, withIntermediateDirectories: true)
        if echoCancellation {
            do {
                // The tap first: it silences other apps and feeds the audio Meet plays instead.
                try system.start(writingTo: session.systemTrack)
                mic.playback = system.forwarded
                try mic.start(writingTo: session.microphoneTrack)
                isCancellingEcho = true
                return
            } catch {
                // Never leave the meeting muted: fall back to plain recording.
                echoCancellationError = error
                mic.stop()
                system.stop()
                (mic, system) = Self.recorders(microphoneUID, echoCancellation: false, onSamples)
            }
        }
        isCancellingEcho = false
        try mic.start(writingTo: session.microphoneTrack)
        do {
            try system.start(writingTo: session.systemTrack)
        } catch {
            mic.stop()
            throw error
        }
    }

    /// Stops both tracks and reports what the system tap delivered.
    @discardableResult
    public func stop() -> CaptureStats? {
        system.stop()
        mic.stop()
        return system.stats
    }
}
