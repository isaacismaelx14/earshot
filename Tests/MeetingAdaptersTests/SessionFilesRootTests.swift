import Foundation
import Testing
@testable import MeetingAdapters

@Suite("SessionFiles.root")
struct SessionFilesRootTests {
    let home = URL(fileURLWithPath: "/home/test")

    func defaults() -> UserDefaults {
        let name = "earshot-tests-\(UUID())"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func defaultsToMeetingsInTheHomeFolder() {
        #expect(SessionFiles.resolveRoot(defaults: defaults(), home: home).path == "/home/test/Meetings")
    }

    @Test func meetingsRootDefaultOverridesIt() {
        let defaults = defaults()
        defaults.set("/tmp/demo", forKey: "meetingsRoot")
        #expect(SessionFiles.resolveRoot(defaults: defaults, home: home).path == "/tmp/demo")
    }

    @Test func overrideExpandsTheTilde() {
        let defaults = defaults()
        defaults.set("~/Demo", forKey: "meetingsRoot")
        let root = SessionFiles.resolveRoot(defaults: defaults, home: home)
        #expect(root.path == NSString(string: "~/Demo").expandingTildeInPath)
    }

    @Test func blankOverrideIsIgnored() {
        let defaults = defaults()
        defaults.set("  ", forKey: "meetingsRoot")
        #expect(SessionFiles.resolveRoot(defaults: defaults, home: home).path == "/home/test/Meetings")
    }
}
