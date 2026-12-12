import Foundation
import MeetingCore

/// Routes the recording's audio to the live captioner, which can be swapped mid-meeting when
/// the language changes, and collects the first seconds of speech to detect the language.
/// Called from the audio threads, so its state sits behind a lock.
final class LiveFeed: @unchecked Sendable {
    private let lock = NSLock()
    private var current: (any LiveCaptioning)?
    private var collector: SpeechSampleCollector?
    private var microphoneSamples = 0
    private let onSpeech: @Sendable ([Float]) -> Void

    static let sampleRate = 16_000.0

    init(captioner: (any LiveCaptioning)?, detectsLanguage: Bool, onSpeech: @escaping @Sendable ([Float]) -> Void) {
        current = captioner
        collector = detectsLanguage ? SpeechSampleCollector(sampleRate: Self.sampleRate, seconds: 5) : nil
        self.onSpeech = onSpeech
    }

    var captioner: (any LiveCaptioning)? {
        get { lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }

    /// Seconds recorded so far, to place captions from a captioner started mid-meeting.
    var elapsed: Double { lock.withLock { Double(microphoneSamples) / Self.sampleRate } }

    func stopDetecting() { lock.withLock { collector = nil } }

    func ingest(_ samples: [Float], from track: AudioTrack) {
        let (captioner, speech): ((any LiveCaptioning)?, [Float]?) = lock.withLock {
            if track == .microphone { microphoneSamples += samples.count }
            let speech = collector?.add(samples)
            if speech != nil { collector = nil }
            return (current, speech)
        }
        captioner?.ingest(samples, from: track)
        if let speech { onSpeech(speech) }
    }
}
