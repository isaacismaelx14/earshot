import Testing
@testable import MeetingCore

@Suite("AudioSetup")
struct AudioSetupTests {
    let fifine = "usb-fifine"
    let builtIn = "BuiltInMicrophoneDevice"

    @Test func onTheMacSpeakersItUsesTheBuiltInMicWithEchoCancellation() {
        let setup = AudioSetup.choose(preferredMicrophone: fifine, builtInMicrophone: builtIn, playsOnBuiltInSpeakers: true, automatic: true)
        #expect(setup == AudioSetup(microphoneUID: builtIn, echoCancellation: true, switchedMicrophone: true))
    }

    @Test func withHeadphonesItKeepsYourMicWithoutEchoCancellation() {
        let setup = AudioSetup.choose(preferredMicrophone: fifine, builtInMicrophone: builtIn, playsOnBuiltInSpeakers: false, automatic: true)
        #expect(setup == AudioSetup(microphoneUID: fifine, echoCancellation: false, switchedMicrophone: false))
    }

    @Test func whenTheBuiltInMicIsAlreadyChosenNothingIsSwitched() {
        let setup = AudioSetup.choose(preferredMicrophone: builtIn, builtInMicrophone: builtIn, playsOnBuiltInSpeakers: true, automatic: true)
        #expect(setup == AudioSetup(microphoneUID: builtIn, echoCancellation: true, switchedMicrophone: false))
    }

    @Test func turnedOffItNeverCancelsOrSwitches() {
        let setup = AudioSetup.choose(preferredMicrophone: fifine, builtInMicrophone: builtIn, playsOnBuiltInSpeakers: true, automatic: false)
        #expect(setup == AudioSetup(microphoneUID: fifine, echoCancellation: false, switchedMicrophone: false))
    }

    @Test func withoutABuiltInMicItKeepsYourMic() {
        let setup = AudioSetup.choose(preferredMicrophone: fifine, builtInMicrophone: nil, playsOnBuiltInSpeakers: true, automatic: true)
        #expect(setup == AudioSetup(microphoneUID: fifine, echoCancellation: false, switchedMicrophone: false))
    }
}
