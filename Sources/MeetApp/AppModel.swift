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

    /// Beta: on the Mac's speakers, record with the built-in mic and cancel the meeting's echo.
    /// Off by default; it can mute what you hear. A new key so earlier installs start off too.
    var echoCancellation: Bool {
        didSet { defaults.set(echoCancellation, forKey: Self.echoCancellationKey) }
    }
    private static let echoCancellationKey = "echoCancellationBeta"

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

    /// The language live captions use. `detected` when Earshot heard it rather than being told.
    struct LiveLanguage: Equatable {
        let code: String
        let detected: Bool
    }

    /// `nil` while Earshot is still listening to detect it.
    private(set) var liveLanguage: LiveLanguage?
    private(set) var isDetectingLanguage = false

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let files = SessionFiles()
    @ObservationIgnored private let voiceprints = JSONVoiceprintStore()
    @ObservationIgnored private var recorder: MeetingRecorder?
    @ObservationIgnored private var currentSession: RecordingSession?
    @ObservationIgnored private var continuingSession: RecordingSession?
    @ObservationIgnored private var transcriber: (language: String, instance: WhisperKitTranscriber)?
    @ObservationIgnored private var liveFeed: LiveFeed?
    @ObservationIgnored private var captionerLanguage = ""
    @ObservationIgnored private var captionSink: AsyncStream<CaptionUpdate>.Continuation?
    @ObservationIgnored private var captionBoard = CaptionBoard(labels: [:])
    @ObservationIgnored private var liveLoop: Task<Void, Never>?

    init() {
        myName = defaults.string(forKey: "myName") ?? NSFullUserName()
        language = defaults.string(forKey: "language") ?? ""
        microphoneUID = defaults.string(forKey: "microphoneUID") ?? ""
        echoCancellation = defaults.bool(forKey: Self.echoCancellationKey)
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
        // Detection loads the transcription model; never make it start a download mid-meeting.
        let modelReady = await currentTranscriber(language: language).isModelDownloaded
        guard !isRecording else { return }
        refreshMicrophones()
        let session = files.newSession()
        let continuing = options.continuing.flatMap { id in meetings.first { $0.id == id } }
        let meetingLanguage = options.language.isEmpty ? (continuing?.details.language ?? "") : options.language
        try? files.save(MeetingDetails(title: options.title, language: meetingLanguage), in: session)

        let (captionUpdates, captionSink) = AsyncStream<CaptionUpdate>.makeStream()
        let chosenLanguage = meetingLanguage.isEmpty ? language : meetingLanguage
        // With Auto-detect, captions start in the Mac's language until Earshot hears the meeting's.
        captionerLanguage = chosenLanguage.isEmpty ? Self.macLanguage : chosenLanguage
        let captioner = Self.makeCaptioner(language: captionerLanguage) { captionSink.yield($0) }
        let detects = chosenLanguage.isEmpty && captioner != nil && modelReady
        liveLanguage = detects ? nil : LiveLanguage(code: captionerLanguage, detected: false)
        isDetectingLanguage = detects
        let feed = LiveFeed(captioner: captioner, detectsLanguage: detects) { [weak self] speech in
            Task { @MainActor in await self?.detectLiveLanguage(from: speech) }
        }
        liveFeed = feed
        let levels = levels
        levels.reset()
        let setup = plannedAudioSetup()
        let recorder = MeetingRecorder(
            microphoneUID: setup.microphoneUID,
            echoCancellation: setup.echoCancellation,
            onSamples: { samples, track in
                feed.ingest(samples, from: track)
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

    /// The meeting a newly opened library window should show, once.
    func takeFocusRequest() -> String? {
        defer { focusedMeetingRequest = nil }
        return focusedMeetingRequest
    }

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

    /// Saves the meeting's language (empty means the app-wide setting) and transcribes it again in it.
    func transcribe(_ entry: MeetingEntry, inLanguage language: String) async {
        guard !isBusy else { return }
        try? files.save(MeetingDetails(title: entry.details.title, language: language), in: entry.session)
        reload()
        await transcribe(entry.session)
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
        let captioner = liveFeed?.captioner
        let sink = captionSink
        liveFeed = nil
        captionSink = nil
        liveStatus = .off
        isDetectingLanguage = false
        // Let the recognizer settle what it was still guessing, then close the stream.
        Task {
            await captioner?.stop()
            sink?.finish()
        }
    }

    private static var macLanguage: String { Locale.current.language.languageCode?.identifier ?? "en" }

    /// Listens to the first seconds of speech and switches the captions to that language.
    private func detectLiveLanguage(from speech: [Float]) async {
        guard let feed = liveFeed, isDetectingLanguage else { return }
        let code = try? await currentTranscriber(language: language).detectLanguage(of: speech)
        // The recording may have ended, or you may have picked a language meanwhile.
        guard feed === liveFeed, isDetectingLanguage else { return }
        isDetectingLanguage = false
        guard let code else {
            liveLanguage = LiveLanguage(code: captionerLanguage, detected: false)
            return
        }
        liveLanguage = LiveLanguage(code: code, detected: true)
        if code != captionerLanguage { switchCaptions(to: code) }
    }

    /// Sets the meeting's language while recording: captions switch now, and the transcript
    /// uses it when you stop.
    func changeLiveLanguage(to code: String) {
        guard isRecording, let session = currentSession, !code.isEmpty else { return }
        liveFeed?.stopDetecting()
        isDetectingLanguage = false
        liveLanguage = LiveLanguage(code: code, detected: false)
        let title = files.details(of: session).title
        try? files.save(MeetingDetails(title: title, language: code), in: session)
        if code != captionerLanguage { switchCaptions(to: code) }
    }

    private func switchCaptions(to code: String) {
        guard let feed = liveFeed, let sink = captionSink else { return }
        let offset = feed.elapsed
        guard let next = Self.makeCaptioner(language: code, onUpdate: { sink.yield($0.shifted(by: offset)) }) else { return }
        let previous = feed.captioner
        feed.captioner = nil
        captionerLanguage = code
        liveStatus = .preparing
        Task { [weak self] in
            await previous?.stop()
            do {
                try await next.prepare()
                try await next.start()
            } catch {
                guard feed === self?.liveFeed else { return }
                self?.liveStatus = .unavailable("\(error)")
                return
            }
            guard let self, feed === liveFeed else { return await next.stop() }
            feed.captioner = next
            liveStatus = .listening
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
        var learnedVoice = false
        do {
            if !isExistingPerson, !TranscriptDocument.isAnonymous(target),
               let embedding = files.unknownSpeakers(of: entry.session)[speaker] {
                try EnrollSpeaker(voiceprints: voiceprints).run(name: target, embedding: embedding)
                learnedVoice = true
            }
            try files.save(updated, in: entry.session)
            try files.forgetUnknownSpeaker(speaker, in: entry.session)
        } catch {
            phase = .failed("Could not update the speaker: \(error.localizedDescription)")
            return
        }
        reload()
        if isExistingPerson {
            showNotice("Merged \(speaker) into \(target).")
        } else if learnedVoice {
            showNotice("Saved as \(target). Earshot will recognize this voice next time.")
        } else {
            showNotice("Renamed to \(target).")
        }
    }

    // MARK: Voice profiles

    /// Renames a saved voice, and the person in every transcript where they appear.
    func renameVoice(_ name: String, to newName: String) {
        let target = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty, target != name else { return }
        editVoices({ VoiceprintEdits.renaming(name, to: target, in: $0) }, relabel: name, as: target)
        showNotice("Renamed \(name) to \(target) in all meetings.")
    }

    /// Joins two saved voices that are the same person, keeping `target`'s name everywhere.
    func mergeVoice(_ name: String, into target: String) {
        editVoices({ VoiceprintEdits.merging(name, into: target, in: $0) }, relabel: name, as: target)
        showNotice("Merged \(name) into \(target).")
    }

    /// Forgets a voice. Past transcripts keep the name; new meetings won't recognize it.
    func deleteVoice(_ name: String) {
        editVoices({ VoiceprintEdits.removing(name, from: $0) }, relabel: nil, as: nil)
        showNotice("Forgot \(name)'s voice.")
    }

    private func editVoices(_ edit: ([Voiceprint]) -> [Voiceprint], relabel old: String?, as new: String?) {
        do {
            try voiceprints.replaceAll(with: edit(try voiceprints.all()))
            if let old, let new {
                for entry in meetings {
                    guard let document = files.document(of: entry.session, me: displayName),
                          document.speakers.contains(where: { $0.name == old })
                    else { continue }
                    try files.save(document.relabeling(old, as: new), in: entry.session)
                }
            }
        } catch {
            phase = .failed("Could not update the voices: \(error.localizedDescription)")
        }
        reload()
    }

    /// Names of every voice Earshot already recognizes.
    var knownVoices: [String] {
        _ = revision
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
        // Bumped on every reload: editing a transcript leaves `meetings` equal, and an equal
        // value doesn't notify the views reading the transcript.
        revision += 1
    }

    /// Changes whenever files on disk changed, for views that read transcripts or voices.
    private(set) var revision = 0

    /// A short confirmation shown after an edit, like naming a speaker.
    private(set) var notice: String?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    func showNotice(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    // MARK: Onboarding

    /// Downloads the transcription model, and the live captions language when the Mac has them,
    /// so the first recording doesn't wait for them.
    func prepareModels() async throws {
        try await currentTranscriber(language: language).prepare()
        if let captioner = Self.makeCaptioner(language: language, onUpdate: { _ in }) {
            try await captioner.prepare()
        }
    }

    /// Adds the made-up sample meeting and returns its id, to open it.
    @discardableResult
    func addSampleMeeting() -> String? {
        let session = files.newSession()
        do {
            try files.save(SampleMeeting.details, in: session)
            try files.save(SampleMeeting.document(me: displayName), in: session)
        } catch {
            return nil
        }
        reload()
        return session.directory.lastPathComponent
    }


    func document(for entry: MeetingEntry) -> TranscriptDocument? {
        _ = revision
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
