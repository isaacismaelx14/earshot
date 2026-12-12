import MeetingCore
import SwiftUI

/// The app's first screen. Set up a recording, watch it come in as live captions, then follow it
/// through transcription: one place for the whole flow.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    let onOpen: (String) -> Void
    @State private var options = AppModel.RecordingOptions()
    @FocusState private var titleFocused: Bool

    private enum Stage: Equatable { case setup, recording(since: Date), finished(String) }

    private var stage: Stage {
        if case .recording(let since) = model.phase { return .recording(since: since) }
        if let id = model.lastRecordedMeetingId { return .finished(id) }
        return .setup
    }

    var body: some View {
        Group {
            switch stage {
            case .setup: setup
            case .recording(let since): RecordingStage(since: since, title: options.title)
            case .finished(let id): finished(id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.smooth(duration: 0.3), value: stage)
        .navigationTitle("Earshot")
        .onAppear { titleFocused = stage == .setup }
    }

    // MARK: Setup

    private var setup: some View {
        @Bindable var model = model

        return VStack(spacing: Space.xl) {
            Spacer(minLength: 0)

            Text("New recording")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.bottom, -Space.l)

            TextField("Untitled meeting", text: $options.title)
                .textFieldStyle(.plain)
                .font(.system(size: 28, weight: .semibold))
                .multilineTextAlignment(.center)
                .focused($titleFocused)
                .onSubmit(start)

            VStack(spacing: 0) {
                OptionRow(icon: "globe", title: "Language") {
                    Picker("Language", selection: $options.language) {
                        Text("Default (\(Languages.name(for: model.language)))").tag("")
                        Divider()
                        ForEach(Languages.all.filter { !$0.code.isEmpty }, id: \.code) { Text($0.name).tag($0.code) }
                    }
                }
                Divider().padding(.leading, 42)
                OptionRow(icon: "mic", title: "Microphone") { MicrophonePicker() }
                Divider().padding(.leading, 42)
                OptionRow(icon: "arrow.triangle.merge", title: "Add to") {
                    Picker("Add to", selection: $options.continuing) {
                        Text("A new meeting").tag(MeetingEntry.ID?.none)
                        if !model.meetings.isEmpty {
                            Section("Continue a meeting") {
                                ForEach(model.meetings.prefix(8)) { meeting in
                                    Text(meeting.displayName).tag(Optional(meeting.id))
                                }
                            }
                        }
                    }
                }
            }
            .labelsHidden()
            .card()

            VStack(spacing: Space.s) {
                if model.plannedAudioSetup().switchedMicrophone {
                    Label(AppModel.speakersNotice, systemImage: "speaker.wave.2")
                }
                if options.continuing != nil {
                    Label("When you stop, this recording is appended to that meeting and transcribed together.", systemImage: "info.circle")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)

            VStack(spacing: Space.s) {
                RecordButton(isRecording: false, size: 76, action: start)
                    .disabled(model.isBusy)
                Text(model.isBusy ? "Finishing the previous meeting…" : "Start recording")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, Space.m)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: 440)
        .padding(.horizontal, Space.page)
        .padding(.vertical, Space.xl)
        .animation(.snappy, value: options.continuing)
    }

    private func start() {
        guard !model.isBusy else { return }
        Task { await model.startRecording(options) }
    }

    // MARK: Finished

    private func finished(_ id: String) -> some View {
        let isWorking = model.phase == .transcribing(meetingId: id)
        let meeting = model.meetings.first { $0.id == id }
        let hasTranscript = meeting?.hasTranscript ?? false

        return VStack(spacing: Space.xl) {
            VStack(spacing: Space.m) {
                if isWorking {
                    ProgressView().controlSize(.large).frame(height: 44)
                } else {
                    Image(systemName: hasTranscript ? "checkmark.circle.fill" : "waveform")
                        .font(.system(size: 40))
                        .foregroundStyle(hasTranscript ? Color.green : .secondary)
                        .frame(height: 44)
                }
                VStack(spacing: Space.xs) {
                    Text(isWorking ? "Transcribing…" : hasTranscript ? "Transcript ready" : "Recording saved")
                        .font(.title2.weight(.semibold))
                    Text(meeting?.displayName ?? id)
                        .foregroundStyle(.secondary)
                    if isWorking {
                        Text("This keeps going if you leave this screen.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.top, Space.xs)
                    }
                }
            }
            .multilineTextAlignment(.center)

            VStack(spacing: Space.s) {
                Button { onOpen(id) } label: { Text("Open meeting").frame(minWidth: 160) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                Button("New recording") {
                    options = AppModel.RecordingOptions()
                    model.clearLastRecording()
                    titleFocused = true
                }
                .buttonStyle(.borderless)
                .disabled(isWorking)
            }
        }
        .padding(Space.page)
    }
}

// MARK: - Recording

/// Live captions with the clock, level meters and the stop button.
private struct RecordingStage: View {
    @Environment(AppModel.self) private var model
    let since: Date
    let title: String
    @State private var stopArmed = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            captions
            Divider()
            controls
        }
    }

    private var header: some View {
        HStack(spacing: Space.m) {
            Circle().fill(.red).frame(width: 9, height: 9)
                .phaseAnimator([1.0, 0.3]) { dot, opacity in dot.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.9) }
            VStack(alignment: .leading, spacing: 1) {
                Text(title.isEmpty ? "Untitled meeting" : title)
                    .font(.headline)
                    .lineLimit(1)
                Text(statusText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            LiveLanguageMenu()
            TimelineView(.periodic(from: since, by: 1)) { context in
                Text(MeetingFormat.clock(context.date.timeIntervalSince(since)))
                    .font(.system(.title2, design: .rounded).weight(.medium).monospacedDigit())
                    .contentTransition(.numericText(countsDown: false))
            }
        }
        .padding(.horizontal, Space.page)
        .padding(.vertical, Space.m)
    }

    private var statusText: String {
        switch model.liveStatus {
        case .preparing: "Getting captions ready. The first time per language macOS downloads a model."
        case .listening: "Recording"
        case .unavailable(let reason): "Recording. Live captions unavailable (\(reason))."
        case .off: "Recording"
        }
    }

    @ViewBuilder private var captions: some View {
        if model.captions.isEmpty {
            ContentUnavailableView {
                Label(model.liveStatus.isUnavailable ? "No live captions" : "Listening…", systemImage: "waveform")
                    .symbolEffect(.variableColor.iterative, isActive: !model.liveStatus.isUnavailable)
            } description: {
                Text(model.liveStatus.isUnavailable
                    ? "The recording is fine. You get the full transcript when you stop."
                    : "Words show up here as soon as someone speaks.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            CaptionList(paragraphs: model.captions, me: model.myName)
        }
    }

    private var controls: some View {
        HStack(spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.s) {
                MeterRow(label: model.myName.isEmpty ? "You" : model.myName, color: .accentColor, track: .microphone, meter: model.levels)
                MeterRow(label: "Meeting", color: .orange, track: .system, meter: model.levels)
                if let notice = model.echoCancellationNotice {
                    Label(notice, systemImage: "speaker.wave.2")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: Space.xs) {
                RecordButton(isRecording: true, size: 56) { Task { await model.toggleRecording() } }
                    .disabled(!stopArmed)
                    .opacity(stopArmed ? 1 : 0.4)
                    .task(id: since) {
                        // Ignore the second click of an accidental double click on Record.
                        stopArmed = false
                        try? await Task.sleep(for: .seconds(AppModel.minimumRecordingSeconds))
                        withAnimation(.smooth) { stopArmed = true }
                    }
                Text("Stop").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, Space.page)
        .padding(.vertical, Space.m)
        .background(.bar)
    }
}

extension AppModel.LiveStatus {
    var isUnavailable: Bool {
        if case .unavailable = self { return true }
        return false
    }
}

// MARK: - Pieces

/// One setting in the options card: icon, label, and its control on the right.
private struct OptionRow<Control: View>: View {
    let icon: String
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: Space.m) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Text(title)
            Spacer(minLength: Space.m)
            control.fixedSize()
        }
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s + 1)
    }
}

/// Bars showing how loud one side of the call has been over the last few seconds.
private struct MeterRow: View {
    let label: String
    let color: Color
    let track: AudioTrack
    let meter: LevelMeter

    var body: some View {
        HStack(spacing: Space.m) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 60, alignment: .leading)
            TimelineView(.animation(minimumInterval: 1 / 30)) { _ in
                let levels = meter.levels(track)
                HStack(alignment: .center, spacing: 2) {
                    ForEach(levels.indices, id: \.self) { index in
                        Capsule()
                            .fill(color.opacity(0.35 + 0.65 * Double(levels[index])))
                            .frame(width: 3, height: 3 + 15 * CGFloat(levels[index]))
                    }
                }
                .frame(height: 18)
                .animation(.easeOut(duration: 0.12), value: levels)
            }
        }
    }
}
