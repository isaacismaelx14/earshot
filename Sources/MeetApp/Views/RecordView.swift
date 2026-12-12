import AppKit
import MeetingCore
import SwiftUI

/// A focused window for recording: name the meeting, pick its language, optionally continue a
/// meeting that got cut, then watch both sides of the conversation come in.
/// The compact recorder window, opened from the menu bar: quick to reach while in a call.
struct RecordView: View {
    @Environment(AppModel.self) private var model
    @State private var options = AppModel.RecordingOptions()
    @FocusState private var titleFocused: Bool
    @State private var stopArmed = false

    private enum Stage: Equatable { case setup, recording(since: Date), finished(String) }

    private var stage: Stage {
        if case .recording(let since) = model.phase { return .recording(since: since) }
        if let id = model.lastRecordedMeetingId { return .finished(id) }
        return .setup
    }

    var body: some View {
        ZStack {
            Background(isRecording: model.isRecording)

            VStack(spacing: 0) {
                switch stage {
                case .setup:
                    setup.transition(.blurReplace)
                case .recording(let since):
                    recording(since: since).transition(.blurReplace)
                case .finished(let id):
                    finished(id).transition(.blurReplace)
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 36)
            .padding(.bottom, 28)
        }
        .overlay(alignment: .topTrailing) {
            Button { WindowRouter.shared.showLibrary() } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .padding(6)
            }
            .buttonStyle(.borderless)
            .help("Open the full Earshot window")
            .accessibilityLabel("Open the full Earshot window")
            .padding(.top, 4)
            .padding(.trailing, 8)
        }
        .frame(width: 440, height: 600)
        .animation(.spring(duration: 0.5, bounce: 0.2), value: stage)
        .onAppear { titleFocused = stage == .setup }
    }

    // MARK: Setup

    private var setup: some View {
        @Bindable var model = model

        return VStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text("New recording")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField("Untitled meeting", text: $options.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 26, weight: .semibold))
                    .focused($titleFocused)
                    .onSubmit(start)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 0) {
                OptionRow(icon: "globe", title: "Language") {
                    Picker("Language", selection: $options.language) {
                        Text("Default (\(Languages.name(for: model.language)))").tag("")
                        Divider()
                        ForEach(Languages.all.filter { !$0.code.isEmpty }, id: \.code) { Text($0.name).tag($0.code) }
                    }
                }
                Divider().padding(.leading, 40)
                OptionRow(icon: "mic", title: "Microphone") {
                    MicrophonePicker()
                }
                if model.plannedAudioSetup().switchedMicrophone {
                    Label(AppModel.speakersNotice, systemImage: "speaker.wave.2")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 40)
                        .padding(.trailing, 12)
                        .padding(.bottom, 8)
                }
                Divider().padding(.leading, 40)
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
            .padding(.vertical, 4)
            .background(.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator.opacity(0.6)))

            if options.continuing != nil {
                Label("When you stop, this recording is appended to that meeting and transcribed together.", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Spacer(minLength: 0)

            VStack(spacing: 12) {
                MiniRecordButton(isRecording: false, action: start)
                    .disabled(model.isBusy)
                Text(model.isBusy ? "Finishing the previous meeting…" : "Start recording")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .animation(.snappy, value: options.continuing)
    }

    private func start() {
        Task { await model.startRecording(options) }
    }

    // MARK: Recording

    private func recording(since: Date) -> some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle().fill(.red).frame(width: 8, height: 8)
                        .phaseAnimator([1.0, 0.25]) { dot, opacity in dot.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.8) }
                    Text("Recording")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.red)
                }
                Text(options.title.isEmpty ? "Untitled meeting" : options.title)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                LiveLanguageMenu()
            }

            TimelineView(.periodic(from: since, by: 1)) { context in
                Text(Self.clock(context.date.timeIntervalSince(since)))
                    .font(.system(size: 54, weight: .light, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(countsDown: false))
                    .animation(.snappy, value: Int(context.date.timeIntervalSince(since)))
            }

            VStack(spacing: 14) {
                MeterRow(label: model.myName.isEmpty ? "You" : model.myName, color: .accentColor, track: .microphone, meter: model.levels)
                MeterRow(label: "Meeting", color: .orange, track: .system, meter: model.levels)
            }

            LivePeek()

            if let notice = model.echoCancellationNotice {
                Label(notice, systemImage: "speaker.wave.2.bubble")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            VStack(spacing: 12) {
                MiniRecordButton(isRecording: true) { Task { await model.toggleRecording() } }
                    .disabled(!stopArmed)
                    .opacity(stopArmed ? 1 : 0.45)
                    .task(id: since) {
                        // Ignore the second click of an accidental double click on Record.
                        stopArmed = false
                        try? await Task.sleep(for: .seconds(AppModel.minimumRecordingSeconds))
                        withAnimation(.smooth) { stopArmed = true }
                    }
                Text("Stop and transcribe")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
            : String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: Finished

    private func finished(_ id: String) -> some View {
        let isWorking = model.phase == .transcribing(meetingId: id)
        let meeting = model.meetings.first { $0.id == id }

        return VStack(spacing: 18) {
            Spacer()
            Image(systemName: isWorking ? "waveform" : "checkmark.circle.fill")
                .font(.system(size: 64, weight: .medium))
                .foregroundStyle(isWorking ? Color.accentColor : .green)
                .symbolEffect(.variableColor.iterative, isActive: isWorking)
                .contentTransition(.symbolEffect(.replace))
                .frame(height: 80)

            VStack(spacing: 6) {
                Text(isWorking ? "Saved. Transcribing…" : "Transcript ready")
                    .font(.title2.weight(.semibold))
                Text(meeting?.displayName ?? id)
                    .foregroundStyle(.secondary)
                if isWorking {
                    Text("You can close this window; it keeps going in the background.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 4)
                }
            }
            .multilineTextAlignment(.center)

            Spacer()

            VStack(spacing: 10) {
                Button {
                    model.focus(meetingId: id)
                    WindowRouter.shared.showLibrary()
                } label: {
                    Text("Open meeting").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("New recording") {
                    options = AppModel.RecordingOptions()
                    model.clearLastRecording()
                    titleFocused = true
                }
                .buttonStyle(.borderless)
            }
        }
        .animation(.smooth, value: isWorking)
    }
}

// MARK: - Pieces

/// The big round button: a red dot that morphs into a stop square while recording.
private struct MiniRecordButton: View {
    let isRecording: Bool
    let action: () -> Void
    @State private var isHovered = false
    @State private var breathe = false

    var body: some View {
        Button(action: action) {
            ZStack {
                if !isRecording {
                    Circle()
                        .stroke(Color.red.opacity(0.35), lineWidth: 2)
                        .scaleEffect(breathe ? 1.28 : 1)
                        .opacity(breathe ? 0 : 1)
                }
                Circle()
                    .fill(.background.opacity(0.6))
                    .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 4))
                    .shadow(color: .red.opacity(isHovered ? 0.45 : 0.25), radius: isHovered ? 22 : 14)
                RoundedRectangle(cornerRadius: isRecording ? 10 : 40, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 1, green: 0.35, blue: 0.32), .red], startPoint: .top, endPoint: .bottom))
                    .frame(width: isRecording ? 38 : 80, height: isRecording ? 38 : 80)
            }
            .frame(width: 104, height: 104)
            .scaleEffect(isHovered ? 1.04 : 1)
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .keyboardShortcut("r")
        .onHover { isHovered = $0 }
        .animation(.spring(duration: 0.45, bounce: 0.35), value: isRecording)
        .animation(.spring(duration: 0.3), value: isHovered)
        .onAppear {
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { breathe = true }
        }
        .help(isRecording ? "Stop (⌘R)" : "Record (⌘R)")
    }
}

private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// One setting in the options card: icon, label, and its control on the right.
private struct OptionRow<Control: View>: View {
    let icon: String
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Text(title)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 12)
            control
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

/// Bars showing how loud one side of the call has been over the last few seconds.
private struct MeterRow: View {
    let label: String
    let color: Color
    let track: AudioTrack
    let meter: LevelMeter

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 64, alignment: .leading)
            TimelineView(.animation(minimumInterval: 1 / 30)) { _ in
                let levels = meter.levels(track)
                HStack(alignment: .center, spacing: 3) {
                    ForEach(levels.indices, id: \.self) { index in
                        Capsule()
                            .fill(color.opacity(0.35 + 0.65 * Double(levels[index])))
                            .frame(width: 4, height: 4 + 34 * CGFloat(levels[index]))
                    }
                }
                .frame(height: 40)
                .animation(.easeOut(duration: 0.12), value: levels)
            }
        }
    }
}

/// The latest line of the live transcript, so you know it's hearing the call.
private struct LivePeek: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let last = model.captions.last {
                VStack(alignment: .leading, spacing: 4) {
                    Text(last.speaker).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    (Text(last.text) + Text(last.text.isEmpty ? "" : " ") + Text(last.pending).foregroundStyle(.secondary))
                        .font(.callout)
                        .lineLimit(3)
                        .truncationMode(.head)  // Keep the newest words in view.
                }
                .id(model.captions.count)
                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            } else {
                Text(placeholder).font(.callout).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .padding(14)
        .background(.background.opacity(0.45), in: RoundedRectangle(cornerRadius: 12))
        .animation(.smooth, value: model.captions.count)
    }

    private var placeholder: String {
        switch model.liveStatus {
        case .preparing: "Getting live transcription ready…"
        case .unavailable: "Live text unavailable. The recording is fine."
        default: "Live text appears as people talk."
        }
    }
}

/// Soft color wash that turns warm while recording.
private struct Background: View {
    let isRecording: Bool

    var body: some View {
        ZStack {
            Rectangle().fill(.windowBackground)
            RadialGradient(
                colors: [(isRecording ? Color.red : Color.accentColor).opacity(0.22), .clear],
                center: .top, startRadius: 0, endRadius: 420
            )
            .animation(.smooth(duration: 1.2), value: isRecording)
        }
        .ignoresSafeArea()
    }
}

/// Languages the transcription models handle well enough to offer.
