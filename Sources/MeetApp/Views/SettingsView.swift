import AppKit
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            VoicesSettingsView()
                .frame(width: 460, height: 380)
                .tabItem { Label("Voices", systemImage: "person.wave.2") }
        }
        .navigationTitle("Earshot Settings")
    }
}

private struct GeneralSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                TextField("Your name", text: $model.myName, prompt: Text(NSFullUserName()))
            } footer: {
                Text("Labels your side of the conversation in transcripts.")
            }

            Section("Recording") {
                MicrophonePicker()

                Picker("Language", selection: $model.language) {
                    ForEach(Languages.all, id: \.code) { Text($0.name).tag($0.code) }
                }

                Toggle(isOn: $model.echoCancellation) {
                    HStack(spacing: 6) {
                        Text("Cancel echo from speakers")
                        Text("Beta")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(.orange.opacity(0.2), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                    Text("When the call plays on the Mac's speakers, Earshot records with the MacBook microphone and removes the call's echo. It may mute the call's sound or fail in other ways.")
                }
                .disabled(model.isRecording)

                if model.echoCancellation {
                    Button("Report a Problem with Echo Cancellation…") { Feedback.open(.bug) }
                        .buttonStyle(.link)
                }
            }
            .labelStyle(.titleOnly)

            Section {
                LabeledContent("Meetings folder") {
                    Button(model.meetingsFolder.path) {
                        NSWorkspace.shared.open(model.meetingsFolder)
                    }
                    .buttonStyle(.link)
                    .lineLimit(1)
                    .truncationMode(.middle)
                }
            } header: {
                Text("Storage")
            }

            Section {
                LabeledContent("Version", value: AppVersion.current)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
