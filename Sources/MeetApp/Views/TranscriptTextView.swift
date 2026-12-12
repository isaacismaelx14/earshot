import AppKit
import MeetingCore
import SwiftUI

/// The whole transcript as one text view: selectable across lines (copy any range), with the
/// speaker name and the timestamp of each line clickable.
struct TranscriptTextView: NSViewRepresentable {
    let document: TranscriptDocument
    let colors: SpeakerColors
    let playingIndex: Int?
    let onPlay: (Int) -> Void
    let onSpeaker: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.contentView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        let textView = ReadableTextView()
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true
        scrollView.documentView = textView
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.linkTextAttributes = [.cursor: NSCursor.pointingHand]
        textView.delegate = context.coordinator
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView, let storage = textView.textStorage else { return }

        if coordinator.renderedDocument != document || coordinator.renderedColors != colors {
            let rendered = Self.render(document, colors: colors)
            storage.setAttributedString(rendered.text)
            coordinator.lineRanges = rendered.lineRanges
            coordinator.renderedDocument = document
            coordinator.renderedColors = colors
            coordinator.highlighted = nil
        }

        if coordinator.highlighted != playingIndex {
            if let old = coordinator.highlighted, old < coordinator.lineRanges.count {
                storage.removeAttribute(.backgroundColor, range: coordinator.lineRanges[old])
            }
            if let new = playingIndex, new < coordinator.lineRanges.count {
                let range = coordinator.lineRanges[new]
                storage.addAttribute(.backgroundColor, value: NSColor.controlAccentColor.withAlphaComponent(0.16), range: range)
                textView.scrollRangeToVisible(range)
            }
            coordinator.highlighted = playingIndex
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TranscriptTextView
        var renderedDocument: TranscriptDocument?
        var renderedColors: SpeakerColors?
        var lineRanges: [NSRange] = []
        var highlighted: Int?

        init(_ parent: TranscriptTextView) {
            self.parent = parent
        }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let url = link as? URL, let index = Int(url.lastPathComponent),
                  index < parent.document.utterances.count else { return false }
            switch url.host() {
            case "play": parent.onPlay(index)
            case "speaker": parent.onSpeaker(parent.document.utterances[index].speaker)
            default: return false
            }
            return true
        }
    }

    // MARK: Rendering

    private static func render(_ document: TranscriptDocument, colors: SpeakerColors) -> (text: NSAttributedString, lineRanges: [NSRange]) {
        let text = NSMutableAttributedString()
        var lineRanges: [NSRange] = []

        for (index, utterance) in document.utterances.enumerated() {
            let header = NSMutableParagraphStyle()
            header.paragraphSpacingBefore = index == 0 ? 0 : 20
            header.paragraphSpacing = 4

            text.append(NSAttributedString(string: utterance.speaker, attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: colors.nsColor(for: utterance.speaker),
                .link: URL(string: "meet://speaker/\(index)")!,
                .paragraphStyle: header,
            ]))
            text.append(NSAttributedString(string: "   ", attributes: [.paragraphStyle: header]))
            text.append(NSAttributedString(string: "▶ \(TranscriptFormatter.timestamp(utterance.start))", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: NSColor.tertiaryLabelColor,
                .link: URL(string: "meet://play/\(index)")!,
                .paragraphStyle: header,
                .toolTip: "Play this line",
            ]))
            text.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: header]))

            let body = NSMutableParagraphStyle()
            body.lineHeightMultiple = 1.3
            let start = text.length
            text.append(NSAttributedString(string: utterance.text, attributes: [
                .font: NSFont.systemFont(ofSize: 14),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: body,
            ]))
            lineRanges.append(NSRange(location: start, length: text.length - start))
            if index < document.utterances.count - 1 {
                text.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: body]))
            }
        }
        return (text, lineRanges)
    }
}

/// One stable color per speaker, in order of appearance; I always get the accent color.
struct SpeakerColors: Equatable {
    private static let palette: [NSColor] = [
        .systemOrange, .systemPurple, .systemGreen, .systemPink, .systemTeal, .systemIndigo, .systemBrown, .systemRed,
    ]
    private let assigned: [String: Int]
    private let me: String

    init(_ document: TranscriptDocument) {
        me = document.me
        assigned = Dictionary(
            uniqueKeysWithValues: document.speakers.map(\.name).filter { $0 != document.me }.enumerated().map { ($1, $0) }
        )
    }

    func nsColor(for speaker: String) -> NSColor {
        if speaker == me { return .controlAccentColor }
        guard let index = assigned[speaker] else { return .secondaryLabelColor }
        return Self.palette[index % Self.palette.count]
    }

    func color(for speaker: String) -> Color { Color(nsColor: nsColor(for: speaker)) }
}

/// Keeps lines at a comfortable reading length by centering a column of at most `maxLineWidth`.
private final class ReadableTextView: NSTextView {
    private let maxLineWidth: CGFloat = 760

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let horizontal = max(28, (newSize.width - maxLineWidth) / 2)
        if textContainerInset.width != horizontal {
            textContainerInset = NSSize(width: horizontal, height: 22)
        }
    }
}
