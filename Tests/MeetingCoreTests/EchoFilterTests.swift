import Testing
@testable import MeetingCore

@Suite("EchoFilter")
struct EchoFilterTests {
    func text(_ start: Double, _ end: Double, _ text: String) -> TimedText {
        TimedText(start: start, end: end, text: text)
    }

    @Test func dropsMyLinesThatAreTheSpeakerPlayingBack() {
        let others = [text(53, 57, "Claro, como que varía, depende del día, del antojo...")]
        let mine = [text(53.4, 58, "Claro, como que varía, depende del día, del antojo.")]
        #expect(EchoFilter.removeEcho(from: mine, heardIn: others).isEmpty)
    }

    @Test func keepsMyOwnWordsAroundTheEcho() {
        let others = [text(22, 30, "Uff, mira, no tengo gustos propios porque no como.")]
        let mine = [text(19, 31, "Me gustaría saber cuál es tu comida favorita. Uff, mira, no tengo gustos propios porque no como.")]
        #expect(EchoFilter.removeEcho(from: mine, heardIn: others).map(\.text) == ["Me gustaría saber cuál es tu comida favorita."])
    }

    @Test func dropsShortEchoesToo() {
        let others = [text(10, 11, "Thank you.")]
        let mine = [text(10.5, 11.2, "thank you")]
        #expect(EchoFilter.removeEcho(from: mine, heardIn: others).isEmpty)
    }

    @Test func keepsTheSameWordsWhenSaidAtAnotherMoment() {
        let others = [text(0, 4, "Exactamente, eso puede variar muchísimo.")]
        let mine = [text(60, 64, "Exactamente, eso puede variar muchísimo.")]
        #expect(EchoFilter.removeEcho(from: mine, heardIn: others) == mine)
    }

    @Test func keepsWhatOnlyISaid() {
        let others = [text(0, 5, "¿Qué tienes en mente hoy?")]
        let mine = [text(1, 4, "Me gustaría saber cuál es tu comida favorita")]
        #expect(EchoFilter.removeEcho(from: mine, heardIn: others) == mine)
    }

    @Test func ignoresAccentsCaseAndPunctuation() {
        let others = [text(0, 3, "Aquí contigo, curiosa. ¿Qué tienes en mente?")]
        let mine = [text(0, 3, "aqui contigo curiosa que tienes en mente")]
        #expect(EchoFilter.removeEcho(from: mine, heardIn: others).isEmpty)
    }
}
