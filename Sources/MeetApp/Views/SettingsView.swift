import AppKit
import SwiftUI

struct SettingsView: View {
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
                    Text("Cancel echo from speakers")
                    Text("When the call plays on the Mac's speakers, Earshot records with the MacBook microphone and removes the call's echo. With headphones it uses your microphone as chosen.")
                }
                .disabled(model.isRecording)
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
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle("Earshot Settings")
    }
}
