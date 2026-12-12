import Testing
@testable import MeetingCore

@Suite("MicrophoneSelection")
struct MicrophoneSelectionTests {
    let connected = ["built-in", "airpods"]

    @Test func usesTheSavedMicrophoneWhenConnected() {
        #expect(MicrophoneSelection.resolve(saved: "airpods", connected: connected) == "airpods")
    }

    @Test func fallsBackToSystemDefaultWhenSavedOneIsUnplugged() {
        #expect(MicrophoneSelection.resolve(saved: "usb-mic", connected: connected) == nil)
    }

    @Test func noSavedChoiceMeansSystemDefault() {
        #expect(MicrophoneSelection.resolve(saved: nil, connected: connected) == nil)
        #expect(MicrophoneSelection.resolve(saved: "", connected: connected) == nil)
    }
}
