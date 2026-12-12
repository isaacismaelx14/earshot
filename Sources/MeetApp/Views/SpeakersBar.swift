import MeetingCore
import SwiftUI

/// Everyone in the meeting as chips. Clicking one lets you listen to them, name them, or merge
/// them into someone else when the AI split one person into two voices.
struct SpeakersBar: View {
    let meeting: MeetingEntry
    let document: TranscriptDocument
    let colors: SpeakerColors
    @Binding var selected: String?
    let onPlaySample: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(document.speakers, id: \.name) { speaker in
                    SpeakerChip(speaker: speaker, color: colors.color(for: speaker.name), isMe: speaker.name == document.me) {
                        selected = speaker.name
                    }
                    .popover(isPresented: binding(for: speaker.name), arrowEdge: .bottom) {
                        SpeakerEditor(
                            meeting: meeting,
                            document: document,
                            speaker: speaker,
                            color: colors.color(for: speaker.name),
                            onPlaySample: { onPlaySample(speaker.name) },
                            onDone: { selected = nil }
                        )
                    }
                }
            }
            .padding(.horizontal, Space.page)
            .padding(.vertical, 10)
        }
    }

    private func binding(for name: String) -> Binding<Bool> {
        Binding(get: { selected == name }, set: { if !$0, selected == name { selected = nil } })
    }
}

private struct SpeakerChip: View {
    let speaker: TranscriptDocument.Speaker
    let color: Color
    let isMe: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        let isAnonymous = TranscriptDocument.isAnonymous(speaker.name)
        Button(action: action) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(speaker.name).fontWeight(.medium)
                Text(Duration.seconds(speaker.seconds).formatted(.units(allowed: [.hours, .minutes], width: .narrow)))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if isAnonymous {
                    Image(systemName: "questionmark.circle.fill")
                        .foregroundStyle(.orange)
                        .help("Unrecognized voice. Click to name it.")
                }
            }
            .font(.callout)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(isHovered ? 0.2 : 0.1), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(isAnonymous ? 0.5 : 0.25), style: StrokeStyle(lineWidth: 1, dash: isAnonymous ? [3, 2] : [])))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(isMe ? "You" : "Listen, rename or merge")
    }
}

private struct SpeakerEditor: View {
    @Environment(AppModel.self) private var model
    let meeting: MeetingEntry
    let document: TranscriptDocument
    let speaker: TranscriptDocument.Speaker
    let color: Color
    let onPlaySample: () -> Void
    let onDone: () -> Void
    @State private var name = ""

    var body: some View {
        let isMe = speaker.name == document.me
        let isAnonymous = TranscriptDocument.isAnonymous(speaker.name)

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Circle().fill(color).frame(width: 12, height: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(speaker.name).font(.title3.weight(.semibold))
                    Text("\(speaker.lines == 1 ? "1 line" : "\(speaker.lines) lines") · \(Duration.seconds(speaker.seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onPlaySample) {
                    Label("Listen", systemImage: "play.fill")
                }
                .help("Play their longest line")
            }

            if isMe {
                Text("This is you, recorded from your microphone. Change your name in Settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text(isAnonymous ? "Who is this?" : "Rename")
                        .font(.subheadline.weight(.medium))
                    HStack {
                        TextField("Name", text: $name)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(rename)
                        Button("Save", action: rename)
                            .keyboardShortcut(.defaultAction)
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if isAnonymous {
                        Text("Earshot will recognize this voice in future meetings.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if !others.isEmpty || !knownVoices.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Same person as…")
                            .font(.subheadline.weight(.medium))
                        Menu {
                            if !others.isEmpty {
                                Section("In this meeting") {
                                    ForEach(others, id: \.self) { other in
                                        Button(other) { merge(into: other) }
                                    }
                                }
                            }
                            if !knownVoices.isEmpty {
                                Section("Known voices") {
                                    ForEach(knownVoices, id: \.self) { voice in
                                        Button(voice) { merge(into: voice) }
                                    }
                                }
                            }
                        } label: {
                            Label("Merge \(speaker.name) into…", systemImage: "arrow.triangle.merge")
                        }
                        Text("Use it when the AI split one person into two voices.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear { name = isAnonymous ? "" : speaker.name }
    }

    private var others: [String] {
        document.speakers.map(\.name).filter { $0 != speaker.name && $0 != document.me }
    }

    private var knownVoices: [String] {
        model.knownVoices.filter { voice in voice != document.me && !document.speakers.contains { $0.name == voice } }
    }

    private func rename() {
        model.relabel(speaker.name, as: name, in: meeting)
        onDone()
    }

    private func merge(into other: String) {
        model.relabel(speaker.name, as: other, in: meeting)
        onDone()
    }
}
