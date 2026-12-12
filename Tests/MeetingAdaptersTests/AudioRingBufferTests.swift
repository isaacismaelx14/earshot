import Testing
@testable import MeetingAdapters

@Suite("AudioRingBuffer")
struct AudioRingBufferTests {
    @Test func deinterleavesWhatWasWritten() {
        let ring = AudioRingBuffer(channels: 2, capacity: 8)
        ring.write(interleaved: [1, -1, 2, -2, 3, -3])

        #expect(ring.read(frames: 3) == [[1, 2, 3], [-1, -2, -3]])
        #expect(ring.availableFrames == 0)
    }

    @Test func padsWithSilenceWhenItRunsDry() {
        let ring = AudioRingBuffer(channels: 1, capacity: 8)
        ring.write(interleaved: [1, 2])

        #expect(ring.read(frames: 4) == [[1, 2, 0, 0]])
    }

    @Test func dropsTheOldestAudioWhenFullSoDelayStaysShort() {
        let ring = AudioRingBuffer(channels: 1, capacity: 4)
        ring.write(interleaved: [1, 2, 3])
        ring.write(interleaved: [4, 5, 6])

        #expect(ring.read(frames: 4) == [[3, 4, 5, 6]])
    }

    @Test func continuesAcrossTheWrapAround() {
        let ring = AudioRingBuffer(channels: 1, capacity: 4)
        ring.write(interleaved: [1, 2, 3])
        _ = ring.read(frames: 2)
        ring.write(interleaved: [4, 5, 6])

        #expect(ring.read(frames: 4) == [[3, 4, 5, 6]])
    }
}
