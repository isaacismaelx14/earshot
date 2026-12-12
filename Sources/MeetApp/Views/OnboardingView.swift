import SwiftUI

/// First-launch setup: every permission and download in one place, then a short tour.
struct OnboardingView: View {
    static let completedKey = "completedOnboarding"

    @Environment(AppModel.self) private var model
    @State private var permissions = Permissions()
    @State private var step: Step = .welcome
    @State private var download: DownloadState = .idle
    @State private var addSample = true
    @State private var tourPage = 0

    private enum Step: Int, CaseIterable { case welcome, permissions, setup, tour }
    private enum DownloadState: Equatable { case idle, running, done, failed(String) }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .welcome: welcome
                case .permissions: permissionsStep
                case .setup: setup
                case .tour: tour
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 48)
            .padding(.top, 40)
            .transition(.push(from: .trailing))

            Divider()
            footer
        }
        .frame(width: 640, height: 540)
        .animation(.smooth, value: step)
        .onAppear { permissions.refresh() }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 18) {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
            Text("Welcome to Earshot")
                .font(.largeTitle.weight(.bold))
            Text("Earshot records your meetings and turns them into transcripts, entirely on this Mac. No audio or text ever leaves it.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Text("Setup takes a minute: a few permissions, a model download, and a quick tour.")
                .foregroundStyle(.tertiary)
            Spacer()
        }
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            header("Permissions", "Earshot needs these to hear both sides of a call. Allow them now so nothing interrupts your first meeting.")

            PermissionRow(
                icon: "mic.fill", title: "Microphone", detail: "To record your voice.",
                state: permissions.microphone,
                request: { Task { await permissions.requestMicrophone() } },
                openSettings: Permissions.openMicrophoneSettings
            )
            PermissionRow(
                icon: "speaker.wave.2.fill", title: "Meeting audio",
                detail: "To record what Zoom, Meet or Teams play. macOS calls it “System Audio Recording”.",
                state: permissions.meetingAudio,
                request: { Task { await permissions.requestMeetingAudio() } },
                openSettings: Permissions.openMeetingAudioSettings
            )

            Button {
                Task { await permissions.requestAll() }
            } label: {
                Label("Allow All", systemImage: "checkmark.shield")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .disabled(permissions.allAsked)
            Spacer()
        }
    }

    private var setup: some View {
        @Bindable var model = model

        return VStack(alignment: .leading, spacing: 20) {
            header("Your setup", "You can change all of this later in Settings.")

            Form {
                TextField("Your name", text: $model.myName, prompt: Text("Shown for your lines"))
                Picker("Meetings are usually in", selection: $model.language) {
                    ForEach(Languages.all, id: \.code) { Text($0.name).tag($0.code) }
                }
                Toggle("Add a sample meeting to try things out", isOn: $addSample)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: 170)

            VStack(alignment: .leading, spacing: 8) {
                switch download {
                case .idle:
                    Button("Download the Transcription Model") { startDownload() }
                    Text("About 1 GB, once. Otherwise it downloads when you finish your first meeting.")
                        .font(.caption).foregroundStyle(.secondary)
                case .running:
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Downloading the model… you can keep going.")
                    }
                case .done:
                    Label("Models ready", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed(let message):
                    Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Try Again") { startDownload() }
                }
            }
            Spacer()
        }
    }

    private var tour: some View {
        let card = TourCard.all[tourPage]
        return VStack(spacing: 20) {
            Text("How to use Earshot")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
            Image(systemName: card.icon)
                .font(.system(size: 54))
                .foregroundStyle(.tint)
                .frame(height: 70)
                .contentTransition(.symbolEffect(.replace))
            Text(card.title).font(.title.weight(.semibold))
            Text(card.body)
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let shortcut = card.shortcut {
                Text(shortcut)
                    .font(.callout.monospaced())
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            }
            Spacer()
            HStack(spacing: 8) {
                ForEach(TourCard.all.indices, id: \.self) { index in
                    Circle()
                        .fill(index == tourPage ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                        .onTapGesture { tourPage = index }
                }
            }
        }
        .animation(.smooth, value: tourPage)
    }

    // MARK: Parts

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.largeTitle.weight(.bold))
            Text(subtitle).foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack {
            if step != .welcome {
                Button("Back") { goBack() }
            }
            Spacer()
            if step == .welcome {
                Button("Skip Setup") { finish() }.buttonStyle(.borderless)
            }
            Button(primaryTitle) { goForward() }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private var primaryTitle: String {
        switch step {
        case .welcome: "Get Started"
        case .tour: tourPage == TourCard.all.count - 1 ? "Start Using Earshot" : "Next"
        default: "Continue"
        }
    }

    private func goForward() {
        switch step {
        case .welcome: step = .permissions
        case .permissions: step = .setup
        case .setup:
            if download == .idle { startDownload() }
            step = .tour
        case .tour:
            if tourPage < TourCard.all.count - 1 { tourPage += 1 } else { finish() }
        }
    }

    private func goBack() {
        if step == .tour, tourPage > 0 { tourPage -= 1; return }
        step = Step(rawValue: step.rawValue - 1) ?? .welcome
    }

    private func startDownload() {
        download = .running
        Task {
            do {
                try await model.prepareModels()
                download = .done
            } catch {
                download = .failed("The download failed. Check your connection.")
            }
        }
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: Self.completedKey)
        if addSample, step == .tour, let id = model.addSampleMeeting() {
            model.focus(meetingId: id)
        }
        WindowRouter.shared.showLibrary()
        WindowRouter.shared.closeOnboarding()
    }
}

private struct PermissionRow: View {
    let icon: String
    let title: String
    let detail: String
    let state: Permissions.State
    let request: () -> Void
    let openSettings: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            switch state {
            case .notAsked:
                Button("Allow", action: request)
            case .granted:
                Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .asked:
                Button("Check in Settings", action: openSettings).buttonStyle(.link)
            case .denied:
                Button("Open Settings", action: openSettings)
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct TourCard {
    let icon: String
    let title: String
    let body: String
    let shortcut: String?

    static let all = [
        TourCard(
            icon: "globe", title: "Pick the language",
            body: "Choose it before you record, or leave Auto-detect. While recording, Earshot shows the language it heard and lets you change it.",
            shortcut: nil
        ),
        TourCard(
            icon: "record.circle", title: "Record a meeting",
            body: "Start a recording when your call begins. Earshot records your microphone and the meeting app separately, so it knows who said what.",
            shortcut: "⌘R"
        ),
        TourCard(
            icon: "pip.enter", title: "Switch to the Mini Recorder",
            body: "During a call, shrink Earshot to a small floating recorder. The big window closes so it doesn't use resources.",
            shortcut: "⇧⌘R"
        ),
        TourCard(
            icon: "text.alignleft", title: "Read and fix the transcript",
            body: "When you stop, Earshot transcribes on this Mac. Rename speakers, or use Transcribe again to pick another language.",
            shortcut: nil
        ),
        TourCard(
            icon: "exclamationmark.bubble", title: "Tell us what went wrong",
            body: "Help ▸ Report a Transcription Problem opens a GitHub issue for you to fill in. Nothing is sent until you submit it.",
            shortcut: nil
        ),
    ]
}
