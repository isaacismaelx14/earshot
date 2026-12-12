import AppKit
import SwiftUI

struct MenuContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StatusHeader()

            Button {
                if model.isRecording {
                    Task { await model.toggleRecording() }
                } else {
                    openWindow(id: WindowID.record)
                    NSApp.activate(ignoringOtherApps: true)
                }
            } label: {
                Label(
                    model.isRecording ? "Stop recording" : "New recording…",
                    systemImage: model.isRecording ? "stop.fill" : "record.circle"
                )
                .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(model.isRecording ? .red : .accentColor)

            MicrophonePicker()

            if let warning = model.captureWarning {
                Notice(text: warning, systemImage: "exclamationmark.triangle.fill", tint: .orange) {
                    model.dismissCaptureWarning()
                }
            }

            if case .failed(let message) = model.phase {
                Notice(text: message, systemImage: "xmark.octagon.fill", tint: .red) {
                    model.dismissError()
                }
            }

            if !model.meetings.isEmpty {
                Divider()
                Text("Recent")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(model.meetings.prefix(3)) { meeting in
                    Button {
                        model.focus(meetingId: meeting.id)
                        showLibrary()
                    } label: {
                        HStack {
                            Text(meeting.displayName).lineLimit(1)
                            Spacer()
                            if !meeting.hasTranscript {
                                Image(systemName: "text.badge.xmark")
                                    .foregroundStyle(.secondary)
                                    .help("Not transcribed")
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            HStack {
                Button("Open Earshot", action: showLibrary)
                Spacer()
                SettingsLink { Image(systemName: "gearshape") }
                    .help("Settings")
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .help("Quit")
            }
            .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(width: 280)
    }

    private func showHome() {
        model.showHome()
        showLibrary()
    }

    private func showLibrary() {
        openWindow(id: WindowID.library)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct StatusHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.phase {
        case .recording(let since):
            TimelineView(.periodic(from: since, by: 1)) { context in
                Label(elapsed(from: since, to: context.date), systemImage: "circle.fill")
                    .foregroundStyle(.red)
                    .font(.headline.monospacedDigit())
            }
        case .transcribing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Transcribing…").font(.headline)
            }
        case .idle, .failed:
            Text("Earshot").font(.headline)
        }
    }

    private func elapsed(from start: Date, to now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(start))
        return String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }
}

struct Notice: View {
    let text: String
    let systemImage: String
    let tint: Color
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: systemImage).foregroundStyle(tint)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .controlSize(.small)
        }
        .padding(8)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}
