import SwiftUI

/// Chooses which input device records your side of the meeting.
struct MicrophonePicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Picker(selection: $model.microphoneUID) {
            Text("System default").tag("")
            if !model.microphones.isEmpty { Divider() }
            ForEach(model.microphones) { device in
                Text(device.name).tag(device.id)
            }
            if !model.microphoneUID.isEmpty, !model.microphones.contains(where: { $0.id == model.microphoneUID }) {
                // Saved device is unplugged: keep the choice visible; recording falls back to the default.
                Text("Default (mic unplugged)").tag(model.microphoneUID)
            }
        } label: {
            Label("Microphone", systemImage: "mic")
        }
        .disabled(model.isRecording)
        .help(model.isRecording ? "Stop recording to change the microphone." : "Microphone used for your voice.")
        .onAppear { model.refreshMicrophones() }
    }
}
