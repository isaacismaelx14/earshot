/// Which microphone to record and whether to cancel echo, picked from where the sound plays.
///
/// Echo cancellation only works when the microphone and the speakers share a clock: the
/// MacBook's own microphone and speakers. With headphones there's no echo to cancel, so the
/// preferred (usually better) microphone is kept.
public struct AudioSetup: Equatable, Sendable {
    public let microphoneUID: String?
    public let echoCancellation: Bool
    /// True when the built-in microphone replaces the one you chose.
    public let switchedMicrophone: Bool

    public init(microphoneUID: String?, echoCancellation: Bool, switchedMicrophone: Bool) {
        self.microphoneUID = microphoneUID
        self.echoCancellation = echoCancellation
        self.switchedMicrophone = switchedMicrophone
    }

    public static func choose(
        preferredMicrophone: String?,
        builtInMicrophone: String?,
        playsOnBuiltInSpeakers: Bool,
        automatic: Bool
    ) -> AudioSetup {
        guard automatic, playsOnBuiltInSpeakers, let builtInMicrophone else {
            return AudioSetup(microphoneUID: preferredMicrophone, echoCancellation: false, switchedMicrophone: false)
        }
        return AudioSetup(
            microphoneUID: builtInMicrophone,
            echoCancellation: true,
            switchedMicrophone: preferredMicrophone != nil && preferredMicrophone != builtInMicrophone
        )
    }
}
