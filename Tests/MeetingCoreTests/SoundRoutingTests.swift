import Testing
@testable import MeetingCore

@Suite("SoundRouting")
struct SoundRoutingTests {
    let speakers = OutputDestination(name: "MacBook Pro Speakers", isBuiltInSpeakers: true)
    let headphones = OutputDestination(name: "AirPods", isBuiltInSpeakers: false)

    private func app(_ name: String, _ destinations: [OutputDestination]) -> AppOutput {
        AppOutput(app: name, destinations: destinations)
    }

    @Test func nothingPlayingFollowsTheDefaultOutput() {
        #expect(SoundRouting.playsOnBuiltInSpeakers(apps: [], defaultOutputIsBuiltInSpeakers: true))
        #expect(!SoundRouting.playsOnBuiltInSpeakers(apps: [], defaultOutputIsBuiltInSpeakers: false))
    }

    @Test func teamsOnTheSpeakersWinsOverHeadphonesAsDefault() {
        let apps = [app("Teams", [speakers])]
        #expect(SoundRouting.playsOnBuiltInSpeakers(apps: apps, defaultOutputIsBuiltInSpeakers: false))
    }

    @Test func teamsOnHeadphonesWinsOverSpeakersAsDefault() {
        let apps = [app("Teams", [headphones])]
        #expect(!SoundRouting.playsOnBuiltInSpeakers(apps: apps, defaultOutputIsBuiltInSpeakers: true))
    }

    @Test func oneAppElsewhereDisablesCancellation() {
        let apps = [app("Teams", [speakers]), app("Music", [headphones])]
        #expect(!SoundRouting.playsOnBuiltInSpeakers(apps: apps, defaultOutputIsBuiltInSpeakers: true))
    }

    @Test func allAppsOnTheSpeakersEnablesCancellation() {
        let apps = [app("Teams", [speakers]), app("Music", [speakers])]
        #expect(SoundRouting.playsOnBuiltInSpeakers(apps: apps, defaultOutputIsBuiltInSpeakers: false))
    }

    @Test func anAppSplitAcrossSpeakersAndElsewhereCountsAsElsewhere() {
        let apps = [app("Teams", [speakers, headphones])]
        #expect(!SoundRouting.playsOnBuiltInSpeakers(apps: apps, defaultOutputIsBuiltInSpeakers: true))
    }

    @Test func anAppWithUnknownDestinationFollowsTheDefaultOutput() {
        let apps = [app("Teams", [])]
        #expect(SoundRouting.playsOnBuiltInSpeakers(apps: apps, defaultOutputIsBuiltInSpeakers: true))
        #expect(!SoundRouting.playsOnBuiltInSpeakers(apps: apps, defaultOutputIsBuiltInSpeakers: false))
    }

    @Test func unknownAppDoesNotOverrideAKnownOneElsewhere() {
        let apps = [app("Teams", []), app("Music", [headphones])]
        #expect(!SoundRouting.playsOnBuiltInSpeakers(apps: apps, defaultOutputIsBuiltInSpeakers: true))
    }
}
