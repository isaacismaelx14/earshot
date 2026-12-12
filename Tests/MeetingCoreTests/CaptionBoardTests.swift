import Testing
@testable import MeetingCore

@Suite("CaptionBoard")
struct CaptionBoardTests {
    var board = CaptionBoard(labels: [.microphone: "Alex", .system: "Others"])

    func update(_ track: AudioTrack, _ start: Double, _ end: Double, _ text: String, final: Bool) -> CaptionUpdate {
        CaptionUpdate(track: track, start: start, end: end, text: text, isFinal: final)
    }

    @Test mutating func showsWordsWhileTheyAreStillBeingRecognized() {
        board.apply(update(.system, 0, 1, "Hola cómo", final: false))
        #expect(board.paragraphs == [CaptionParagraph(speaker: "Others", start: 0, text: "", pending: "Hola cómo")])
    }

    @Test mutating func aNewGuessReplacesThePreviousOne() {
        board.apply(update(.system, 0, 1, "Hola co", final: false))
        board.apply(update(.system, 0, 1.5, "Hola cómo estás", final: false))
        #expect(board.paragraphs.map(\.pending) == ["Hola cómo estás"])
    }

    @Test mutating func finalTextReplacesTheGuess() {
        board.apply(update(.system, 0, 1.5, "Hola cómo estás", final: false))
        board.apply(update(.system, 0, 1.5, "Hola, ¿cómo estás?", final: true))
        #expect(board.paragraphs == [CaptionParagraph(speaker: "Others", start: 0, text: "Hola, ¿cómo estás?", pending: "")])
    }

    @Test mutating func keepsGuessingPastWhatIsFinal() {
        board.apply(update(.system, 0, 1.5, "Hola, ¿cómo estás?", final: true))
        board.apply(update(.system, 1.6, 2.5, "todo bien", final: false))
        #expect(board.paragraphs == [CaptionParagraph(speaker: "Others", start: 0, text: "Hola, ¿cómo estás?", pending: "todo bien")])
    }

    @Test mutating func interleavesBothSidesByTime() {
        board.apply(update(.system, 0, 2, "¿Me escuchan?", final: true))
        board.apply(update(.microphone, 2.5, 3, "Sí, perfecto", final: true))
        board.apply(update(.system, 3.5, 5, "Genial", final: false))
        #expect(board.paragraphs.map(\.speaker) == ["Others", "Alex", "Others"])
    }

    @Test mutating func startsANewParagraphAfterALongPause() {
        board.apply(update(.system, 0, 2, "Primero.", final: true))
        board.apply(update(.system, 2.5, 4, "Seguido.", final: true))
        board.apply(update(.system, 20, 22, "Mucho después.", final: true))
        #expect(board.paragraphs.map(\.text) == ["Primero. Seguido.", "Mucho después."])
    }

    @Test mutating func ignoresBlankResults() {
        board.apply(update(.system, 0, 1, "  ", final: true))
        board.apply(update(.microphone, 0, 1, "", final: false))
        #expect(board.paragraphs.isEmpty)
    }
}
