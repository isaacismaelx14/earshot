import AppKit
import MeetingCore
import SwiftUI

struct MeetingDetailView: View {
    @Environment(AppModel.self) private var model
    let meeting: MeetingEntry
    let player: SegmentPlayer
    @State private var selectedSpeaker: String?

    var body: some View {
        let document = model.document(for: meeting)
        let isTranscribingThis = model.phase == .transcribing(meetingId: meeting.id)
        let isLive = model.liveMeetingId == meeting.id && document == nil

        VStack(alignment: .leading, spacing: 0) {
            header(document)
                .readableColumn()

            if isLive {
                Divider()
                LiveTranscriptView(isFinalizing: isTranscribingThis)
            } else if let document, !document.utterances.isEmpty {
                let colors = SpeakerColors(document)
                SpeakersBar(
                    meeting: meeting,
                    document: document,
                    colors: colors,
                    selected: $selectedSpeaker,
                    onPlaySample: { playSample(of: $0, in: document) }
                )
                .readableColumn()
                Divider()
                TranscriptTextView(
                    document: document,
                    colors: colors,
                    playingIndex: player.playingID,
                    onPlay: { play($0, in: document) },
                    onSpeaker: { selectedSpeaker = $0 }
                )
            } else if isTranscribingThis {
                Divider()
                ContentUnavailableView {
                    ProgressView().controlSize(.large)
                } description: {
                    Text("Transcribing and identifying speakers…")
                    Text("It takes a few minutes for an hour-long meeting.").font(.caption)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if (model.duration(of: meeting) ?? 0) < 1 {
                Divider()
                ContentUnavailableView {
                    Label("Empty recording", systemImage: "waveform.slash")
                } description: {
                    Text("Nothing was recorded here.")
                } actions: {
                    Button("Move to Trash", role: .destructive) { model.trash(meeting) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Divider()
                ContentUnavailableView {
                    Label("Not transcribed yet", systemImage: "waveform")
                } description: {
                    Text("The audio is saved. Transcribe it whenever you like.")
                } actions: {
                    Button("Transcribe") { Task { await model.transcribe(meeting.session) } }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(model.isBusy || model.isRecording)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) {
            if let notice = model.notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(radius: 8, y: 2)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.smooth, value: model.notice)
        .navigationTitle(meeting.displayName)
        .toolbar {
            ToolbarItemGroup {
                if let document, !document.utterances.isEmpty {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(TranscriptFormatter.markdown(document.utterances), forType: .string)
                    } label: {
                        Label("Copy transcript", systemImage: "doc.on.doc")
                    }
                    .help("Copy the whole transcript")
                }

                Menu {
                    Section("Transcribe again in") {
                        ForEach(Languages.all, id: \.code) { language in
                            Button(language.name) {
                                Task { await model.transcribe(meeting, inLanguage: language.code) }
                            }
                        }
                    }
                    Divider()
                    Button("Report a Transcription Problem…") { Feedback.open(.transcription) }
                } label: {
                    Label("Transcribe again", systemImage: "arrow.clockwise")
                } primaryAction: {
                    Task { await model.transcribe(meeting.session) }
                }
                .help("Transcribe again, or pick another language (replaces names and merges you made)")
                .disabled(model.isBusy || (model.isRecording && isLive))

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([meeting.directory])
                } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
            }
        }
        .onDisappear { player.stop() }
    }

    private func header(_ document: TranscriptDocument?) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(meeting.displayName)
                .font(.title.weight(.semibold))
                .lineLimit(2)
            HStack(spacing: Space.l) {
                ForEach(details(document), id: \.text) { item in
                    Label(item.text, systemImage: item.icon)
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
        }
        .padding(.horizontal, Space.page)
        .padding(.top, Space.l)
        .padding(.bottom, Space.m)
    }

    private func details(_ document: TranscriptDocument?) -> [(icon: String, text: String)] {
        var items: [(icon: String, text: String)] = []
        if let date = meeting.date {
            items.append(("calendar", date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())))
        }
        if let seconds = model.duration(of: meeting), seconds >= 1 { items.append(("clock", MeetingFormat.duration(seconds))) }
        if let language = meeting.details.language { items.append(("globe", Languages.name(for: language))) }
        if let document, !document.speakers.isEmpty {
            items.append(("person.2", document.speakers.count == 1 ? "1 speaker" : "\(document.speakers.count) speakers"))
        }
        return items
    }

    private func play(_ index: Int, in document: TranscriptDocument) {
        let line = document.utterances[index]
        player.toggle(index, url: model.audioURL(for: document.track(of: line), in: meeting), from: line.start, to: line.end)
    }

    /// Their longest line: long enough to recognize a voice.
    private func playSample(of speaker: String, in document: TranscriptDocument) {
        let longest = document.utterances.indices
            .filter { document.utterances[$0].speaker == speaker }
            .max { document.utterances[$0].end - document.utterances[$0].start < document.utterances[$1].end - document.utterances[$1].start }
        guard let longest else { return }
        let line = document.utterances[longest]
        // Cap the sample: a 2-minute monologue is more than enough.
        player.play(longest, url: model.audioURL(for: document.track(of: line), in: meeting), from: line.start, to: min(line.end, line.start + 20))
    }
}

/// The live captions shown while recording, until the final transcript replaces them.
struct LiveTranscriptView: View {
    @Environment(AppModel.self) private var model
    let isFinalizing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            status
                .padding(.horizontal, Space.page)
                .padding(.vertical, Space.m)
            CaptionList(paragraphs: model.captions, me: model.myName)
        }
    }

    @ViewBuilder private var status: some View {
        HStack(spacing: 8) {
            switch (isFinalizing, model.liveStatus) {
            case (true, _):
                ProgressView().controlSize(.small)
                Text("Live preview. Building the final transcript with speaker names…")
            case (_, .preparing):
                ProgressView().controlSize(.small)
                Text("Getting live captions ready…")
            case (_, .listening):
                Image(systemName: "waveform").foregroundStyle(.red).symbolEffect(.variableColor.iterative)
                Text(model.captions.isEmpty ? "Listening…" : "Live. Names are added when you stop.")
            case (_, .unavailable(let reason)):
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                Text("Live transcription unavailable (\(reason)). The recording continues normally.")
            case (_, .off):
                ProgressView().controlSize(.small)
                Text("Waiting for the final transcript…")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}
