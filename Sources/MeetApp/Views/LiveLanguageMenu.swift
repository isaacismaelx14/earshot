import SwiftUI

/// While recording: the language the captions use, how Earshot got it, and a way to change it.
struct LiveLanguageMenu: View {
    @Environment(AppModel.self) private var model

    private var title: String {
        if model.isDetectingLanguage { return "Detecting language…" }
        guard let live = model.liveLanguage else { return "Language" }
        let name = Languages.name(for: live.code)
        return live.detected ? "\(name) (detected)" : name
    }

    var body: some View {
        Menu {
            Section("This meeting is in") {
                ForEach(Languages.all.filter { !$0.code.isEmpty }, id: \.code) { language in
                    Button {
                        model.changeLiveLanguage(to: language.code)
                    } label: {
                        if model.liveLanguage?.code == language.code {
                            Label(language.name, systemImage: "checkmark")
                        } else {
                            Text(language.name)
                        }
                    }
                }
            }
        } label: {
            // A menu label shows one icon and one text, so the state goes in a single string.
            Label(title, systemImage: model.isDetectingLanguage ? "ear" : "globe")
                .font(.caption.weight(.medium))
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .controlSize(.small)
        .fixedSize()
        .help("Wrong language? Pick the right one. Captions switch now and the transcript uses it.")
    }
}
