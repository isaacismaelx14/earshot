import ArgumentParser
import AVFoundation
import Foundation
import MeetingAdapters
import MeetingCore

@main
struct Meet: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Local meeting recorder and transcriber.",
        subcommands: [Record.self, Transcribe.self, Enroll.self, Voices.self, Mics.self, SimulateLive.self, SimulateCaptions.self]
    )
}

// MARK: - record

struct Record: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Record microphone and system audio into two tracks until Ctrl-C."
    )

    @Option(help: "Session folder. Defaults to ~/Meetings/<date-time>.")
    var out: String?

    @Option(help: "Microphone UID from `meet mics`. Defaults to the system input.")
    var mic: String?

    @Flag(inversion: .prefixedNo, help: "Play the meeting through Meet so your microphone can cancel it as echo.")
    var echoCancellation = false

    @Option(help: .hidden)
    var seconds: Double?

    func run() async throws {
        guard await MeetingRecorder.requestMicrophonePermission() else {
            throw ValidationError("Microphone access denied. Enable it in System Settings › Privacy & Security.")
        }

        let session = out.map { RecordingSession(directory: URL(fileURLWithPath: $0)) }
            ?? SessionFiles().newSession()
        let recorder = MeetingRecorder(
            microphoneUID: MicrophoneSelection.resolve(saved: mic, connected: AudioInputDevices.all().map(\.id)),
            echoCancellation: echoCancellation
        )
        try recorder.start(session)

        print("● Recording to \(session.directory.path) — press Ctrl-C to stop.")
        print("  Echo cancellation: \(recorder.isCancellingEcho ? "on" : "off")\(recorder.echoCancellationError.map { " (\($0))" } ?? "")")
        if let seconds {
            try await Task.sleep(for: .seconds(seconds))
        } else {
            await waitForInterrupt()
        }

        let stats = recorder.stop()
        print("\n■ Saved. Next: meet transcribe \"\(session.directory.path)\" --me <your name>")

        if let stats {
            print("System audio: \(stats.summary)")
            if !stats.hasAudio {
                print("""
                ⚠ No system audio was captured. Check System Settings › Privacy & Security › \
                Screen & System Audio Recording, and allow the app you ran `meet` from.
                """)
            }
        }
    }

    private func waitForInterrupt() async {
        signal(SIGINT, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            source.setEventHandler {
                source.cancel()
                continuation.resume()
            }
            source.resume()
        }
    }
}

// MARK: - transcribe

struct Transcribe: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Transcribe a recorded session, naming the speakers it recognizes."
    )

    @Argument(help: "Session folder created by `meet record`.")
    var session: String

    @Option(help: "Your name, used for the microphone track.")
    var me: String = "Me"

    @Option(help: "Language code, e.g. es or en. Omit to auto-detect.")
    var language: String?

    @Option(help: "WhisperKit model name. Omit to use the recommended one for this Mac.")
    var model: String?

    func run() async throws {
        let session = RecordingSession(directory: URL(fileURLWithPath: session))
        let useCase = TranscribeMeeting(
            transcriber: WhisperKitTranscriber(model: model, language: language),
            diarizer: FluidAudioDiarizer(),
            voiceprints: JSONVoiceprintStore(),
            myName: me
        )

        if SessionFiles().repairTracks(of: session) {
            print("Repaired tracks that were not closed properly.")
        }
        print("Transcribing… (the first run downloads the models)")
        let result = try await useCase.run(session)

        try SessionFiles().save(TranscriptDocument(me: me, utterances: result.utterances), unknownSpeakers: result.unknownSpeakers, in: session)

        print("✓ \(session.transcript.path)")
        if !result.unknownSpeakers.isEmpty {
            let ids = result.unknownSpeakers.keys.sorted().joined(separator: ", ")
            print("Unrecognized speakers: \(ids)")
            print("Name them with: meet enroll \"\(session.directory.path)\" <speaker-id> <name>")
        }
    }
}

// MARK: - enroll

struct Enroll: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Save an unrecognized speaker's voice under a name, so future meetings recognize them."
    )

    @Argument(help: "Session folder that contains unknown-speakers.json.")
    var session: String

    @Argument(help: "Speaker id as shown in the transcript, e.g. S1.")
    var speakerId: String

    @Argument(help: "Person's name.")
    var name: String

    func run() throws {
        let session = RecordingSession(directory: URL(fileURLWithPath: session))
        let unknown = SessionFiles().unknownSpeakers(of: session)
        guard let embedding = unknown[speakerId] else {
            throw ValidationError("No unrecognized speaker '\(speakerId)'. Available: \(unknown.keys.sorted())")
        }
        try EnrollSpeaker(voiceprints: JSONVoiceprintStore()).run(name: name, embedding: embedding)
        print("✓ Enrolled \(name). Run `meet transcribe` again to update this transcript.")
    }
}

// MARK: - simulate-live

/// Replays a recorded track through the live pipeline at full speed, to test it without a meeting.
struct SimulateLive: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "simulate-live",
        abstract: "Replay a WAV through the live transcription pipeline.",
        shouldDisplay: false
    )

    @Argument(help: "WAV file, e.g. a session's system.wav.")
    var file: String

    @Option(help: "Language code, e.g. es or en.")
    var language: String?

    func run() async throws {
        let live = LiveTranscription(
            transcriber: ParakeetLiveTranscriber(languageCode: language),
            labels: [.microphone: "Me", .system: "Others"]
        )
        let feed = LiveAudioFeed { live.ingest($0, from: .system) }

        let audio = try AVAudioFile(forReading: URL(fileURLWithPath: file))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 4096) else { return }
        let clock = ContinuousClock()
        let start = clock.now
        while audio.framePosition < audio.length {
            try audio.read(into: buffer)
            feed.handle(buffer)
            await live.process()
        }
        let elapsed = clock.now - start
        let audioSeconds = Double(audio.length) / audio.processingFormat.sampleRate

        for line in await live.lines {
            print("[\(TranscriptFormatter.timestamp(line.start))] \(line.speaker): \(line.text)")
        }
        print("\n\(Int(audioSeconds)) s of audio in \(elapsed), \(await live.failures) failed chunks")
    }
}

struct SimulateCaptions: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "simulate-captions",
        abstract: "Replay a WAV in real time through live captions and report the delay.",
        shouldDisplay: false
    )

    @Argument(help: "WAV file, e.g. a session's system.wav.")
    var file: String

    @Option(help: "Language code, e.g. es or en.")
    var language: String?

    @Option(help: "Seconds of audio to replay.")
    var seconds: Double = 30

    func run() async throws {
        guard #available(macOS 26.0, *) else { throw ValidationError("Needs macOS 26 or later.") }
        let clock = ContinuousClock()
        let delays = Delays()
        let captioner = AppleLiveCaptioner(language: language) { update in
            let wall = (clock.now - delays.start) / .seconds(1)
            if update.isFinal { delays.add(wall - update.end) }
            print(String(format: "%6.1fs  audio %5.1f–%5.1f  %@  %@", wall, update.start, update.end, update.isFinal ? "FINAL" : "guess", update.text))
        }
        print("Preparing (the first time downloads the language model)…")
        try await captioner.prepare()
        try await captioner.start()
        let feed = LiveAudioFeed { captioner.ingest($0, from: .system) }

        let audio = try AVAudioFile(forReading: URL(fileURLWithPath: file))
        let chunk = AVAudioFrameCount(audio.processingFormat.sampleRate / 10)  // 100 ms
        guard let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: chunk) else { return }
        let limit = AVAudioFramePosition(seconds * audio.processingFormat.sampleRate)
        let replayStart = clock.now
        delays.start = replayStart  // Measure from when the audio starts, not from setup.
        var sent: Double = 0
        while audio.framePosition < min(audio.length, limit) {
            try audio.read(into: buffer)
            feed.handle(buffer)
            sent += Double(buffer.frameLength) / audio.processingFormat.sampleRate
            try await clock.sleep(until: replayStart + .seconds(sent))  // Real-time pace.
        }
        await captioner.stop()
        print(String(format: "\nFinal text arrived %.1f s after the words were spoken, on average (max %.1f s).", delays.average, delays.max))
    }

    final class Delays: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Double] = []
        private var _start = ContinuousClock.now
        var start: ContinuousClock.Instant {
            get { lock.withLock { _start } }
            set { lock.withLock { _start = newValue } }
        }
        func add(_ value: Double) { lock.withLock { values.append(value) } }
        var average: Double { lock.withLock { values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) } }
        var max: Double { lock.withLock { values.max() ?? 0 } }
    }
}

// MARK: - mics

struct Mics: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List microphones and their UIDs.")

    func run() throws {
        let builtIn = AudioInputDevices.builtIn()?.id
        for device in AudioInputDevices.all() {
            print("\(device.name)\t\(device.id)\(device.id == builtIn ? "\t(built-in)" : "")")
        }
        let apps = SoundOutputs.playingApps()
        print("\nSound plays on the Mac's speakers: \(AudioInputDevices.playsOnBuiltInSpeakers() ? "yes" : "no")")
        if apps.isEmpty {
            print("No app is playing sound right now (decided by the default output).")
        } else {
            for app in apps {
                let places = app.destinations.map { $0.isBuiltInSpeakers ? "\($0.name) (Mac speakers)" : $0.name }
                print("  \(app.app) -> \(places.isEmpty ? "unknown (default output)" : places.joined(separator: ", "))")
            }
        }
    }
}

// MARK: - voices

struct Voices: AsyncParsableCommand {
    static let configuration = CommandConfiguration(abstract: "List enrolled voices.")

    func run() throws {
        let names = try JSONVoiceprintStore().all().map(\.name).sorted()
        print(names.isEmpty ? "No enrolled voices yet." : names.joined(separator: "\n"))
    }
}
