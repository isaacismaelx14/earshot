import MeetingCore
import SwiftUI

/// Shared spacing and sizes so every screen lines up.
enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    /// Horizontal inset of full-width content (headers, transcript, captions).
    static let page: CGFloat = 28
    /// Widest line length for reading text.
    static let column: CGFloat = 816
}

extension View {
    /// Lines up with the transcript's centered text column on wide windows.
    func readableColumn() -> some View {
        frame(maxWidth: Space.column, alignment: .leading).frame(maxWidth: .infinity)
    }

    /// A rounded card on the window background, adapting to light and dark.
    func card() -> some View {
        background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
    }
}

/// The record control: a red dot that becomes a stop square while recording.
struct RecordButton: View {
    let isRecording: Bool
    var size: CGFloat = 72
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(.tertiary, lineWidth: 3)
                RoundedRectangle(cornerRadius: isRecording ? size * 0.1 : size, style: .continuous)
                    .fill(.red)
                    .frame(width: size * (isRecording ? 0.36 : 0.76), height: size * (isRecording ? 0.36 : 0.76))
                    .opacity(isHovered ? 0.88 : 1)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .onHover { isHovered = $0 }
        .animation(.spring(duration: 0.35, bounce: 0.2), value: isRecording)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .accessibilityLabel(isRecording ? "Stop recording" : "Start recording")
    }
}

private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// Languages the transcription models handle well enough to offer.
enum Languages {
    static let all: [(code: String, name: String)] = [
        ("", "Auto-detect"),
        ("es", "Spanish"),
        ("en", "English"),
        ("pt", "Portuguese"),
    ]

    static func name(for code: String) -> String {
        all.first { $0.code == code }?.name
            ?? Locale(identifier: "en").localizedString(forLanguageCode: code)?.capitalized
            ?? code
    }
}

enum MeetingFormat {
    static func duration(_ seconds: Double) -> String {
        let text = Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated, zeroValueUnits: .hide))
        return text.isEmpty ? "< 1 min" : text
    }

    /// 05:03, or 1:05:03 past an hour.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
            : String(format: "%02d:%02d", total / 60, total % 60)
    }
}

extension MeetingEntry {
    /// The user's title, or the date and time it was recorded.
    var displayName: String { details.title ?? title }

    var title: String {
        guard let date else { return id }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
