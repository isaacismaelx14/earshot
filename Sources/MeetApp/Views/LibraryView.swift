import AppKit
import MeetingCore
import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var selection: MeetingEntry.ID?
    @State private var player = SegmentPlayer()
    @State private var joining: (later: MeetingEntry, earlier: MeetingEntry)?
    @State private var renaming: MeetingEntry?
    @State private var newTitle = ""

    @ViewBuilder private func rowMenu(_ meeting: MeetingEntry) -> some View {
        Button("Rename…") {
            newTitle = meeting.details.title ?? ""
            renaming = meeting
        }
        if let index = model.meetings.firstIndex(of: meeting), index + 1 < model.meetings.count {
            let earlier = model.meetings[index + 1]
            Button("Join with Previous Recording (\(earlier.displayName))") {
                joining = (meeting, earlier)
            }
            .disabled(model.isBusy || model.isRecording)
        }
        Divider()
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([meeting.directory]) }
    }

    private static let home = "home"

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: $selection) {
                Label {
                    Text("Record")
                } icon: {
                    Image(systemName: model.isRecording ? "record.circle.fill" : "record.circle")
                        .foregroundStyle(.red)
                        .symbolEffect(.pulse, isActive: model.isRecording)
                }
                .tag(Self.home)

                if model.meetings.isEmpty {
                    Section("History") {
                        Text("Your meetings will show up here.")
                            .font(.callout)
                            .foregroundStyle(.tertiary)
                    }
                }
                ForEach(sections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.meetings) { meeting in
                            MeetingRow(meeting: meeting)
                                .tag(meeting.id)
                                .contextMenu { rowMenu(meeting) }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .bottom) {
                Text(AppVersion.label)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .help("Check for updates from the Earshot menu")
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            VStack(spacing: 0) {
                NoticesView()
                if selection == Self.home {
                    HomeView { selection = $0 }
                } else if let meeting = model.meetings.first(where: { $0.id == selection }) {
                    MeetingDetailView(meeting: meeting, player: player)
                        .id(meeting.id)
                } else {
                    ContentUnavailableView("Select a meeting", systemImage: "text.alignleft")
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if model.isRecording, selection != Self.home {
                    Button { selection = Self.home } label: {
                        Label("Recording", systemImage: "record.circle.fill")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(.red)
                    }
                    .help("Go to the recording")
                }
            }
            ToolbarItem(placement: .navigation) {
                // An AppKit-hosted window doesn't get SwiftUI's own sidebar button.
                Button {
                    withAnimation { columns = columns == .detailOnly ? .all : .detailOnly }
                } label: {
                    Label("Toggle Sidebar", systemImage: "sidebar.left")
                }
                .help("Show or hide the sidebar")
            }
            ToolbarItem(placement: .navigation) {
                Button { WindowRouter.shared.showMiniRecorder() } label: {
                    Label("Switch to Mini Recorder", systemImage: "pip.enter")
                }
                .help("Close this window and keep a small floating recorder (⇧⌘R)")
            }
        }
        .onAppear {
            model.reload()
            // A window opened to show a meeting (e.g. "Open meeting") starts on it.
            selection = model.takeFocusRequest() ?? selection ?? Self.home
        }
        .onChange(of: selection) { player.stop() }
        .onChange(of: model.homeRequest) { selection = Self.home }
        .onChange(of: model.focusedMeetingRequest) { _, id in
            if let id { selection = model.takeFocusRequest() ?? id }
        }
        .onChange(of: model.isRecording) { _, isRecording in
            if isRecording { selection = Self.home }
        }
        .confirmationDialog(
            "Join these recordings?",
            isPresented: Binding(get: { joining != nil }, set: { if !$0 { joining = nil } }),
            presenting: joining
        ) { pair in
            Button("Join and transcribe") {
                selection = pair.earlier.id
                Task { await model.merge(pair.later.session, into: pair.earlier.session) }
            }
        } message: { pair in
            Text("“\(pair.later.displayName)” is added to the end of “\(pair.earlier.displayName)” and the whole meeting is transcribed again. The separate copy goes to the Trash.")
        }
        .alert("Rename meeting", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newTitle)
            Button("Save") { if let renaming { model.rename(renaming, to: newTitle) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var sections: [(title: String, meetings: [MeetingEntry])] {
        let calendar = Calendar.current
        var result: [(title: String, meetings: [MeetingEntry])] = []
        for meeting in model.meetings {
            let title: String
            if let date = meeting.date {
                if calendar.isDateInToday(date) { title = "Today" }
                else if calendar.isDateInYesterday(date) { title = "Yesterday" }
                else { title = date.formatted(.dateTime.weekday(.wide).month(.wide).day()) }
            } else {
                title = "Other"
            }
            if result.last?.title == title {
                result[result.count - 1].meetings.append(meeting)
            } else {
                result.append((title, [meeting]))
            }
        }
        return result
    }
}

private struct MeetingRow: View {
    @Environment(AppModel.self) private var model
    let meeting: MeetingEntry

    var body: some View {
        let status = self.status
        HStack(spacing: Space.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(meeting.details.title ?? meeting.date?.formatted(date: .omitted, time: .shortened) ?? meeting.id)
                    .lineLimit(1)
                Text(subtitle(status))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            switch status {
            case .recording:
                Image(systemName: "circle.fill").font(.system(size: 8)).foregroundStyle(.red)
                    .symbolEffect(.pulse)
            case .transcribing:
                ProgressView().controlSize(.small)
            case .pending:
                Image(systemName: "exclamationmark.circle").foregroundStyle(.orange).help("Not transcribed")
            case .done:
                EmptyView()
            }
        }
        .padding(.vertical, 2)
    }

    private enum Status {
        case recording, transcribing, done, pending

        var label: String? {
            switch self {
            case .recording: "Recording"
            case .transcribing: "Transcribing…"
            case .pending: "Not transcribed"
            case .done: nil
            }
        }
    }

    private var status: Status {
        if model.isRecording, model.liveMeetingId == meeting.id { return .recording }
        if model.phase == .transcribing(meetingId: meeting.id) { return .transcribing }
        return meeting.hasTranscript ? .done : .pending
    }

    private func subtitle(_ status: Status) -> String {
        var parts: [String] = []
        if meeting.details.title != nil, let date = meeting.date { parts.append(date.formatted(date: .omitted, time: .shortened)) }
        if status != .recording, let seconds = model.duration(of: meeting), seconds >= 1 { parts.append(MeetingFormat.duration(seconds)) }
        if let label = status.label { parts.append(label) }
        return parts.joined(separator: " · ")
    }
}

/// Errors and capture warnings, shown above the meeting detail.
private struct NoticesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let failure: String? = if case .failed(let message) = model.phase { message } else { nil }

        if model.captureWarning != nil || failure != nil {
            VStack(alignment: .leading, spacing: 8) {
                if let warning = model.captureWarning {
                    Notice(text: warning, systemImage: "exclamationmark.triangle.fill", tint: .orange) {
                        model.dismissCaptureWarning()
                    }
                }
                if let failure {
                    Notice(text: failure, systemImage: "xmark.octagon.fill", tint: .red) {
                        model.dismissError()
                    }
                }
            }
            .padding([.horizontal, .top], Space.l)
        }
    }
}
