import Foundation
import MeetingAdapters
import MeetingCore
import Observation

@MainActor
@Observable
final class AppModel {
    enum Phase: Equatable {
        case idle
        case recording(since: Date)
        case transcribing(meetingId: String)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var meetings: [MeetingEntry] = []
    /// Shown after a recording whose system track came out empty.
    private(set) var captureWarning: String?
    /// Diagnostics of the last recording's system audio capture.
    private(set) var lastCaptureSummary: String?

    var myName: String {
        didSet { defaults.set(myName, forKey: "myName") }
    }

    /// ISO code, or empty for auto-detect.
    var language: String {
        didSet { defaults.set(language, forKey: "language") }
    }

    /// Input device UID to record you from, or empty for the system default.
    var microphoneUID: String {
        didSet { defaults.set(microphoneUID, forKey: "microphoneUID") }
    }

    private(set) var microphones: [AudioInputDevice] = []

    /// Plays the meeting through Earshot so the microphone can cancel it as echo (for speakers).
    /// On the Mac's speakers, record with the built-in mic and cancel the meeting's echo.
    var echoCancellation: Bool {
        didSet { defaults.set(echoCancellation, forKey: "automaticEchoCancellation") }
    }

    /// Set when echo cancellation was on but couldn't start for this recording.
    private(set) var echoCancellationNotice: String?

    enum LiveStatus: Equatable {
        case off
        case preparing
        case listening
        case unavailable(String)
    }

    /// Live captions of the meeting being recorded (or the last one), word by word.
    private(set) var captions: [CaptionParagraph] = []
    private(set) var liveMeetingId: String?
    private(set) var liveStatus: LiveStatus = .off

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let files = SessionFiles()
    @ObservationIgnored private let voiceprints = JSONVoiceprintStore()
    @ObservationIgnored private var recorder: MeetingRecorder?
    @ObservationIgnored private var currentSession: RecordingSession?
    @ObservationIgnored private var continuingSession: RecordingSession?
    @ObservationIgnored private var transcriber: (language: String, instance: WhisperKitTranscriber)?
    @ObservationIgnored private var captioner: (any LiveCaptioning)?
    @ObservationIgnored private var captionSink: AsyncStream<CaptionUpdate>.Continuation?
    @ObservationIgnored private var captionBoard = CaptionBoard(labels: [:])
    @ObservationIgnored private var liveLoop: Task<Void, Never>?

    init() {
        myName = defaults.string(forKey: "myName") ?? NSFullUserName()
        language = defaults.string(forKey: "language") ?? ""
        microphoneUID = defaults.string(forKey: "microphoneUID") ?? ""
        echoCancellation = defaults.object(forKey: "automaticEchoCancellation") as? Bool ?? true
        reload()
        refreshMicrophones()
    }

    /// Re-reads connected input devices (call when a picker appears: AirPods may have just connected).
    func refreshMicrophones() {
        microphones = AudioInputDevices.all()
    }

    var isRecording: Bool {
        if case .recording = phase { return true }
        return false
    }

    var isBusy: Bool {
        if case .transcribing = phase { return true }
        return false
    }

    // MARK: Recording

    /// What the record screen lets you choose before starting.
    struct RecordingOptions {
        var title = ""
        /// ISO code, or empty for the app-wide language.
        var language = ""
        /// A meeting to continue: the new audio is appended to it when you stop.
        var continuing: MeetingEntry.ID?
    }

    /// Live input loudness for the record screen's meters; read by a timeline, not observed.
    @ObservationIgnored let levels = LevelMeter()

    /// The meeting the last recording ended up in, so the record screen can open it.
    private(set) var lastRecordedMeetingId: String?

    func toggleRecording() async {
        isRecording ? stopRecording() : await startRecording(RecordingOptions())
    }

    func startRecording(_ options: RecordingOptions) async {
        guard !isRecording, !isBusy else { return }
        guard await MeetingRecorder.requestMicrophonePermission() else {
            phase = .failed("Microphone access denied. Allow it in System Settings › Privacy & Security › Microphone.")
            return
        }
        refreshMicrophones()
        let session = files.newSession()
        let continuing = options.continuing.flatMap { id in meetings.first { $0.id == id } }
        let meetingLanguage = options.language.isEmpty ? (continuing?.details.language ?? "") : options.language
        try? files.save(MeetingDetails(title: options.title, language: meetingLanguage), in: session)

        let (captionUpdates, captionSink) = AsyncStream<CaptionUpdate>.makeStream()
        let captioner = Self.makeCaptioner(language: meetingLanguage.isEmpty ? language : meetingLanguage) {
            captionSink.yield($0)
        }
        let levels = levels
        levels.reset()
        let setup = plannedAudioSetup()
        let recorder = MeetingRecorder(
            microphoneUID: setup.microphoneUID,
            echoCancellation: setup.echoCancellation,
            onSamples: { samples, track in
                captioner?.ingest(samples, from: track)
                levels.record(samples, from: track)
            }
        )
        do {
            try recorder.start(session)
        } catch {
            phase = .failed("Could not start recording: \(error)")
            return
        }
        self.recorder = recorder
        echoCancellationNotice = recorder.echoCancellationError.map {
            "Echo cancellation couldn't start, so this recording is without it (\($0.localizedDescription))."
        } ?? (setup.switchedMicrophone ? Self.speakersNotice : nil)
        currentSession = session
        continuingSession = continuing?.session
        captureWarning = nil
        lastRecordedMeetingId = nil
        phase = .recording(since: Date())
        startLive(captioner, updates: captionUpdates, sink: captionSink, meetingId: session.directory.lastPathComponent)
        reload()
    }

    static let speakersNotice = "Sound is on the Mac's speakers, so this uses the MacBook microphone with echo cancellation."

    /// The microphone and echo handling a recording started now would use.
    func plannedAudioSetup() -> AudioSetup {
        AudioSetup.choose(
            preferredMicrophone: MicrophoneSelection.resolve(saved: microphoneUID, connected: microphones.map(\.id)),
            builtInMicrophone: AudioInputDevices.builtIn()?.id,
            playsOnBuiltInSpeakers: AudioInputDevices.playsOnBuiltInSpeakers(),
            automatic: echoCancellation
        )
    }

    /// A stop this soon after starting is almost always the second click of a double click.
    static let minimumRecordingSeconds: TimeInterval = 2

    private func stopRecording() {
        guard let recorder, let session = currentSession else { return }
        if case .recording(let since) = phase, Date().timeIntervalSince(since) < Self.minimumRecordingSeconds { return }
        let stats = recorder.stop()
        let continuing = continuingSession
        self.recorder = nil
        currentSession = nil
        continuingSession = nil
        phase = .idle
        stopLive()

        if let stats {
            lastCaptureSummary = stats.summary
        }
        if let stats, !stats.hasAudio {
            captureWarning = """
            No meeting audio was captured (\(stats.summary)). Allow Earshot in System Settings › \
            Privacy & Security › Screen & System Audio Recording, then record again.
            """
        }
        guard let continuing else {
            lastRecordedMeetingId = session.directory.lastPathComponent
            Task { await transcribe(session) }
            return
        }
        lastRecordedMeetingId = continuing.directory.lastPathComponent
        Task { await merge(session, into: continuing) }
    }

    /// Joins a meeting that was recorded in two parts, then transcribes the whole thing again.
    func merge(_ later: RecordingSession, into earlier: RecordingSession) async {
        guard !isBusy else { return }
        phase = .transcribing(meetingId: earlier.directory.lastPathComponent)
        let files = files
        do {
            // Copies up to gigabytes of audio: keep it off the main thread.
            try await Task.detached { try files.merge(later, into: earlier) }.value
        } catch {
            phase = .failed("Could not join the recordings: \(error.localizedDescription)")
            reload()
            return
        }
        durations[earlier.directory.lastPathComponent] = nil
        if liveMeetingId == later.directory.lastPathComponent {
            liveMeetingId = earlier.directory.lastPathComponent
        }
        phase = .idle
        reload()
        await transcribe(earlier)
    }

    /// Bumped to ask the main window to show the record screen.
    private(set) var homeRequest = 0

    func showHome() {
        homeRequest += 1
    }

    /// Asks the library window to show this meeting.
    func focus(meetingId: String) {
        focusedMeetingRequest = meetingId
    }

    private(set) var focusedMeetingRequest: String?

    func clearLastRecording() {
        lastRecordedMeetingId = nil
    }

    /// Moves a meeting's folder to the Trash (recoverable from Finder).
    func trash(_ entry: MeetingEntry) {
        guard entry.id != liveMeetingId || !isRecording else { return }
        do {
            try FileManager.default.trashItem(at: entry.directory, resultingItemURL: nil)
        } catch {
            phase = .failed("Could not move the meeting to the Trash: \(error.localizedDescription)")
        }
        reload()
    }

    func rename(_ entry: MeetingEntry, to title: String) {
        try? files.save(MeetingDetails(title: title, language: entry.details.language), in: entry.session)
        reload()
    }

    /// Called when the app quits: closes the audio files so the recording stays readable.
    func finishRecordingBeforeQuit() {
        guard let recorder else { return }
        recorder.stop()
        self.recorder = nil
        currentSession = nil
        stopLive()
    }

    // MARK: Live transcription

    private var displayName: String { myName.isEmpty ? "Me" : myName }

    private func startLive(
        _ captioner: (any LiveCaptioning)?,
        updates: AsyncStream<CaptionUpdate>,
        sink: AsyncStream<CaptionUpdate>.Continuation,
        meetingId: String
    ) {
        captions = []
        captionBoard = CaptionBoard(labels: [.microphone: displayName, .system: "Others"])
        liveMeetingId = meetingId
        self.captioner = captioner
        captionSink = sink
        guard let captioner else {
            liveStatus = .unavailable("live captions need macOS 26 or later")
            return
        }
        liveStatus = .preparing
        liveLoop = Task { [weak self] in
            do {
                try await captioner.prepare()  // First time per language: macOS downloads the model.
                try await captioner.start()
            } catch {
                self?.liveStatus = .unavailable("\(error)")
                return
            }
            if self?.liveStatus == .preparing { self?.liveStatus = .listening }
            for await update in updates {
                guard let self else { return }
                captionBoard.apply(update)
                captions = captionBoard.paragraphs
            }
        }
    }

    private func stopLive() {
        let captioner = self.captioner
        let sink = captionSink
        self.captioner = nil
        captionSink = nil
        liveStatus = .off
        // Let the recognizer settle what it was still guessing, then close the stream.
        Task {
            await captioner?.stop()
            sink?.finish()
        }
    }

    private static func makeCaptioner(
        language: String, onUpdate: @escaping @Sendable (CaptionUpdate) -> Void
    ) -> (any LiveCaptioning)? {
        guard #available(macOS 26.0, *) else { return nil }
        return AppleLiveCaptioner(language: language, onUpdate: onUpdate)
    }

    // MARK: Transcription

    func transcribe(_ session: RecordingSession) async {
        guard !isBusy, session.directory != currentSession?.directory else { return }
        phase = .transcribing(meetingId: session.directory.lastPathComponent)
        files.repairTracks(of: session)
        let meetingLanguage = files.details(of: session).language ?? language
        let useCase = TranscribeMeeting(
            transcriber: currentTranscriber(language: meetingLanguage),
            diarizer: FluidAudioDiarizer(),
            voiceprints: voiceprints,
            myName: displayName
        )
        do {
            let result = try await useCase.run(session)
            try files.save(
                TranscriptDocument(me: displayName, utterances: result.utterances),
                unknownSpeakers: result.unknownSpeakers,
                in: session
            )
            phase = .idle
            if liveMeetingId == session.directory.lastPathComponent, !isRecording {
                // The final transcript replaces the live preview in the meeting (the captions stay in Live).
                liveMeetingId = nil
            }
        } catch {
            phase = .failed("Transcription failed: \(error.localizedDescription)")
        }
        reload()
    }

    // MARK: Speakers

    /// Renames `speaker` everywhere in the meeting, or merges them into `newName` if that person
    /// already speaks. Naming an anonymous voice also teaches Earshot to recognize it next time.
    func relabel(_ speaker: String, as newName: String, in entry: MeetingEntry) {
        let target = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let document = document(for: entry) else { return }
        let updated = document.relabeling(speaker, as: target)
        guard updated != document else { return }

        let isExistingPerson = document.speakers.contains { $0.name == target } || knownVoices.contains(target)
        do {
            if !isExistingPerson, !TranscriptDocument.isAnonymous(target),
               let embedding = files.unknownSpeakers(of: entry.session)[speaker] {
                try EnrollSpeaker(voiceprints: voiceprints).run(name: target, embedding: embedding)
            }
            try files.save(updated, in: entry.session)
            try files.forgetUnknownSpeaker(speaker, in: entry.session)
        } catch {
            phase = .failed("Could not update the speaker: \(error.localizedDescription)")
        }
        reload()
    }

    /// Names of every voice Earshot already recognizes.
    var knownVoices: [String] {
        _ = meetings
        return ((try? voiceprints.all()) ?? []).map(\.name).sorted()
    }

    func audioURL(for track: AudioTrack, in entry: MeetingEntry) -> URL {
        track == .microphone ? entry.session.microphoneTrack : entry.session.systemTrack
    }

    private func currentTranscriber(language: String) -> WhisperKitTranscriber {
        if let transcriber, transcriber.language == language { return transcriber.instance }
        // Reused across meetings so the model is loaded once per launch.
        let instance = WhisperKitTranscriber(language: language.isEmpty ? nil : language)
        transcriber = (language, instance)
        return instance
    }

    // MARK: Library

    func reload() {
        meetings = (try? files.library()) ?? []
    }


    func document(for entry: MeetingEntry) -> TranscriptDocument? {
        _ = meetings
        return files.document(of: entry.session, me: displayName)
    }

    /// Cached: reading the header of each track is cheap but runs on every redraw otherwise.
    func duration(of entry: MeetingEntry) -> TimeInterval? {
        if let cached = durations[entry.id], entry.id != liveMeetingId { return cached }
        let duration = files.duration(of: entry.session)
        durations[entry.id] = duration
        return duration
    }

    @ObservationIgnored private var durations: [String: TimeInterval?] = [:]

    func dismissError() {
        if case .failed = phase { phase = .idle }
    }

    func dismissCaptureWarning() {
        captureWarning = nil
    }

    var meetingsFolder: URL { files.root }
}

/// Streaming speech recognition for live captions.
protocol LiveCaptioning: AnyObject, Sendable {
    func prepare() async throws
    func start() async throws
    func ingest(_ samples: [Float], from track: AudioTrack)
    func stop() async
}

@available(macOS 26.0, *)
extension AppleLiveCaptioner: LiveCaptioning {}
