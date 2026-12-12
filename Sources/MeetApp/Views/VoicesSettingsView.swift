import SwiftUI

/// The voices Earshot recognizes: rename them, join two that are the same person, or forget one.
struct VoicesSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var renaming: String?
    @State private var newName = ""
    @State private var forgetting: String?

    var body: some View {
        Form {
            Section {
                if model.knownVoices.isEmpty {
                    Text("No saved voices yet. Name a speaker in a meeting and Earshot learns their voice.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(model.knownVoices, id: \.self) { voice in
                        row(voice)
                    }
                }
            } footer: {
                Text("Renaming or merging also updates every meeting where that person appears.")
            }

            if let notice = model.notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .transition(.opacity)
            }
        }
        .formStyle(.grouped)
        .animation(.smooth, value: model.notice)
        .alert("Rename Voice", isPresented: isRenaming) {
            TextField("Name", text: $newName)
            Button("Rename") { if let renaming { model.renameVoice(renaming, to: newName) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("If another saved voice already has this name, the two are merged.")
        }
        .confirmationDialog(
            "Forget \(forgetting ?? "")'s voice?", isPresented: isForgetting, titleVisibility: .visible
        ) {
            Button("Forget Voice", role: .destructive) { if let forgetting { model.deleteVoice(forgetting) } }
        } message: {
            Text("Past transcripts keep the name, but new meetings won't recognize this voice.")
        }
    }

    private func row(_ voice: String) -> some View {
        HStack {
            Image(systemName: "person.wave.2")
                .foregroundStyle(.secondary)
            Text(voice)
            Spacer()
            Menu {
                Button("Rename…") {
                    newName = voice
                    renaming = voice
                }
                let others = model.knownVoices.filter { $0 != voice }
                if !others.isEmpty {
                    Menu("Same Person As") {
                        ForEach(others, id: \.self) { other in
                            Button(other) { model.mergeVoice(voice, into: other) }
                        }
                    }
                }
                Divider()
                Button("Forget Voice…", role: .destructive) { forgetting = voice }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Rename, merge or forget this voice")
        }
    }

    private var isRenaming: Binding<Bool> {
        Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
    }

    private var isForgetting: Binding<Bool> {
        Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } })
    }
}
