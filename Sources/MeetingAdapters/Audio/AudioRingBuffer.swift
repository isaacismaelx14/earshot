import Foundation

/// Hands audio from the system tap to the playback engine. When the reader falls behind, the
/// oldest audio is dropped, so what you hear never lags more than `capacity` frames.
final class AudioRingBuffer: @unchecked Sendable {
    let channels: Int
    let capacity: Int

    private var storage: [Float]  // Interleaved.
    private var readIndex = 0  // In frames.
    private var count = 0
    private let lock = NSLock()

    init(channels: Int, capacity: Int) {
        self.channels = channels
        self.capacity = capacity
        storage = Array(repeating: 0, count: channels * capacity)
    }

    var availableFrames: Int {
        lock.lock(); defer { lock.unlock() }
        return count
    }

    func write(interleaved samples: UnsafeBufferPointer<Float>) {
        let frames = samples.count / channels
        lock.lock(); defer { lock.unlock() }
        for frame in 0..<frames {
            if count == capacity {
                readIndex = (readIndex + 1) % capacity
                count -= 1
            }
            let slot = (readIndex + count) % capacity
            for channel in 0..<channels {
                storage[slot * channels + channel] = samples[frame * channels + channel]
            }
            count += 1
        }
    }

    /// Fills `frames` frames of each channel buffer, with silence past what is available.
    func read(into destinations: [UnsafeMutablePointer<Float>], frames: Int) {
        lock.lock(); defer { lock.unlock() }
        let available = min(frames, count)
        for frame in 0..<frames {
            for (channel, destination) in destinations.enumerated() {
                destination[frame] = frame < available
                    ? storage[((readIndex + frame) % capacity) * channels + min(channel, channels - 1)]
                    : 0
            }
        }
        readIndex = (readIndex + available) % capacity
        count -= available
    }
}

extension AudioRingBuffer {
    func write(interleaved samples: [Float]) {
        samples.withUnsafeBufferPointer { write(interleaved: $0) }
    }

    func read(frames: Int) -> [[Float]] {
        var output = Array(repeating: [Float](repeating: 0, count: frames), count: channels)
        let pointers = output.indices.map { channel in
            UnsafeMutablePointer<Float>.allocate(capacity: frames)
        }
        defer { pointers.forEach { $0.deallocate() } }
        read(into: pointers, frames: frames)
        for channel in output.indices {
            output[channel] = Array(UnsafeBufferPointer(start: pointers[channel], count: frames))
        }
        return output
    }
}
