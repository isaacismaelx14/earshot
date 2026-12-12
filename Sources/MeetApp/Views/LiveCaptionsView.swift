import MeetingCore
import SwiftUI

/// Caption paragraphs that follow the conversation, unless you scroll up to read back.
struct CaptionList: View {
    let paragraphs: [CaptionParagraph]
    let me: String

    @State private var following = true
    @State private var atBottom = true
    private static let bottom = "bottom"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, paragraph in
                        CaptionParagraphView(paragraph: paragraph, isMe: paragraph.speaker == me)
                    }
                    Color.clear.frame(height: 1).id(Self.bottom)
                }
                .padding(.horizontal, Space.page)
                .padding(.vertical, Space.xl)
                .readableColumn()
            }
            .defaultScrollAnchor(.bottom)
            .modifier(FollowDetector(atBottom: $atBottom, following: $following))
            .onChange(of: paragraphs) {
                if following { proxy.scrollTo(Self.bottom, anchor: .bottom) }
            }
            .overlay(alignment: .bottom) {
                if !following {
                    Button {
                        following = true
                        withAnimation(.smooth) { proxy.scrollTo(Self.bottom, anchor: .bottom) }
                    } label: {
                        Label("Jump to live", systemImage: "arrow.down")
                            .font(.callout.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(radius: 6, y: 2)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.smooth, value: following)
        }
    }
}

/// Stops following when you scroll up; resumes when you scroll back to the bottom.
private struct FollowDetector: ViewModifier {
    @Binding var atBottom: Bool
    @Binding var following: Bool

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.containerSize.height >= geometry.contentSize.height - 60
                } action: { _, isAtBottom in
                    atBottom = isAtBottom
                }
                .onScrollPhaseChange { _, phase in
                    // Only a scroll by the user decides; content growing underneath doesn't.
                    if phase == .idle { following = atBottom }
                    else if phase == .interacting || phase == .decelerating { following = atBottom && following }
                }
        } else {
            content
        }
    }
}

private struct CaptionParagraphView: View {
    let paragraph: CaptionParagraph
    let isMe: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(paragraph.speaker)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isMe ? Color.accentColor : Color.orange)
                Text(TranscriptFormatter.timestamp(paragraph.start))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            (Text(paragraph.text)
                + Text(paragraph.text.isEmpty || paragraph.pending.isEmpty ? "" : " ")
                + Text(paragraph.pending).foregroundStyle(.secondary))
                .font(.system(size: 18))
                .lineSpacing(5)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
