import Foundation

/// Fixes WAV files whose recording was cut off before the header was finalized
/// (app killed, crash, Mac shut down). The audio is all there; only the size fields say 0.
enum WavRepair {
    struct Patch: Equatable {
        let offset: Int
        let value: UInt32
    }

    /// Bytes read from the start of the file; the audio data chunk starts well before this.
    static let headerLength = 8192

    /// - Returns: the size fields to rewrite, or `nil` when the file is healthy or not a WAV.
    static func patches(for header: [UInt8], fileSize: UInt64) -> [Patch]? {
        guard header.count >= 12, ascii(header, 0) == "RIFF", ascii(header, 8) == "WAVE" else { return nil }

        var position = 12
        var blockAlign: UInt64 = 1
        while position + 8 <= header.count {
            let id = ascii(header, position)
            let size = UInt64(uint32(header, position + 4))

            if id == "fmt ", position + 22 <= header.count {
                blockAlign = max(1, UInt64(uint16(header, position + 20)))
            }
            if id == "data" {
                let dataStart = UInt64(position + 8)
                guard fileSize > dataStart else { return nil }
                let available = (fileSize - dataStart) / blockAlign * blockAlign
                // Only touch files whose header was never finalized, or claims more than exists.
                guard (size == 0 && available > 0) || size > available,
                      available <= UInt64(UInt32.max) - dataStart else { return nil }
                return [
                    Patch(offset: 4, value: UInt32(dataStart + available - 8)),
                    Patch(offset: position + 4, value: UInt32(available)),
                ]
            }
            position += 8 + Int(size) + Int(size % 2)  // Chunks are padded to even sizes.
        }
        return nil
    }

    /// Rewrites only the header's size fields, in place. Returns whether anything was fixed.
    @discardableResult
    static func repairIfNeeded(_ url: URL) throws -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }

        let fileSize = try handle.seekToEnd()
        try handle.seek(toOffset: 0)
        let header = [UInt8](try handle.read(upToCount: headerLength) ?? Data())
        guard let patches = patches(for: header, fileSize: fileSize) else { return false }

        for patch in patches {
            try handle.seek(toOffset: UInt64(patch.offset))
            try handle.write(contentsOf: withUnsafeBytes(of: patch.value.littleEndian) { Data($0) })
        }
        try handle.synchronize()
        return true
    }

    private static func ascii(_ bytes: [UInt8], _ offset: Int) -> String {
        String(decoding: bytes[offset..<offset + 4], as: UTF8.self)
    }

    private static func uint32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        bytes[offset..<offset + 4].reversed().reduce(0) { $0 << 8 | UInt32($1) }
    }

    private static func uint16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
    }
}
