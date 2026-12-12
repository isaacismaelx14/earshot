import Testing
@testable import MeetingCore

@Suite("TranscriptAssembler")
struct TranscriptAssemblerTests {
    let assembler = TranscriptAssembler(myName: "Alex")

    @Test func labelsMicrophoneTrackWithMyName() {
        let mine = [TimedText(start: 0, end: 2, text: "Hola a todos")]
        let utterances = assembler.assemble(mine: mine, others: [], turns: [], names: [:])
        #expect(utterances == [Utterance(speaker: "Alex", start: 0, end: 2, text: "Hola a todos")])
    }

    @Test func attributesOthersBySpeakerTurnWithLargestOverlap() {
        let others = [TimedText(start: 1, end: 4, text: "Buen día")]
        let turns = [
            SpeakerTurn(speakerId: "S1", start: 0, end: 1.5),
            SpeakerTurn(speakerId: "S2", start: 1.5, end: 5),
        ]
        let utterances = assembler.assemble(mine: [], others: others, turns: turns, names: ["S2": "Juan"])
        #expect(utterances.map(\.speaker) == ["Juan"])
    }

    @Test func fallsBackToSpeakerIdWhenNameIsUnknown() {
        let others = [TimedText(start: 0, end: 1, text: "Hola")]
        let turns = [SpeakerTurn(speakerId: "S1", start: 0, end: 1)]
        let utterances = assembler.assemble(mine: [], others: others, turns: turns, names: [:])
        #expect(utterances.map(\.speaker) == ["S1"])
    }

    @Test func usesGenericLabelWhenNoTurnOverlaps() {
        let others = [TimedText(start: 10, end: 11, text: "¿Me escuchan?")]
        let utterances = assembler.assemble(mine: [], others: others, turns: [], names: [:])
        #expect(utterances.map(\.speaker) == [TranscriptAssembler.unknownSpeaker])
    }

    @Test func givesShortLinesBetweenTurnsToTheNearestSpeaker() {
        // Diarization often skips short replies like "Hey." or "Claro.".
        let others = [TimedText(start: 6, end: 6.5, text: "Claro.")]
        let turns = [
            SpeakerTurn(speakerId: "S1", start: 0, end: 5),
            SpeakerTurn(speakerId: "S2", start: 7, end: 12),
        ]
        let utterances = assembler.assemble(mine: [], others: others, turns: turns, names: [:])
        #expect(utterances.map(\.speaker) == ["S2"])
    }

    @Test func dropsLinesWithoutWords() {
        let mine = [TimedText(start: 0, end: 1, text: "- -"), TimedText(start: 2, end: 3, text: "Hola")]
        let utterances = assembler.assemble(mine: mine, others: [], turns: [], names: [:])
        #expect(utterances.map(\.text) == ["Hola"])
    }

    @Test func interleavesBothTracksChronologically() {
        let mine = [TimedText(start: 0, end: 1, text: "A"), TimedText(start: 4, end: 5, text: "C")]
        let others = [TimedText(start: 2, end: 3, text: "B")]
        let turns = [SpeakerTurn(speakerId: "S1", start: 2, end: 3)]
        let utterances = assembler.assemble(mine: mine, others: others, turns: turns, names: [:])
        #expect(utterances.map(\.text) == ["A", "B", "C"])
    }

    @Test func mergesConsecutiveUtterancesFromSameSpeaker() {
        let mine = [TimedText(start: 0, end: 1, text: "Primero"), TimedText(start: 1, end: 2, text: "segundo")]
        let utterances = assembler.assemble(mine: mine, others: [], turns: [], names: [:])
        #expect(utterances == [Utterance(speaker: "Alex", start: 0, end: 2, text: "Primero segundo")])
    }

    @Test func dropsBlankSegments() {
        let mine = [TimedText(start: 0, end: 1, text: "   ")]
        #expect(assembler.assemble(mine: mine, others: [], turns: [], names: [:]).isEmpty)
    }
}
