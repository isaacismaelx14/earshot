/// Edits to the saved voice profiles, managed from Settings.
public enum VoiceprintEdits {
    /// Renaming onto a name that already has a voice merges the two.
    public static func renaming(_ name: String, to newName: String, in voiceprints: [Voiceprint]) -> [Voiceprint] {
        if name != newName, voiceprints.contains(where: { $0.name == newName }) {
            return merging(name, into: newName, in: voiceprints)
        }
        return voiceprints.map { $0.name == name ? Voiceprint(name: newName, embedding: $0.embedding) : $0 }
    }

    public static func removing(_ name: String, from voiceprints: [Voiceprint]) -> [Voiceprint] {
        voiceprints.filter { $0.name != name }
    }

    /// Keeps one profile whose voice sits between both, so either one still matches it.
    public static func merging(_ name: String, into target: String, in voiceprints: [Voiceprint]) -> [Voiceprint] {
        guard name != target,
              let source = voiceprints.first(where: { $0.name == name }),
              let kept = voiceprints.first(where: { $0.name == target }),
              source.embedding.count == kept.embedding.count
        else { return voiceprints }
        let average = zip(normalized(source.embedding), normalized(kept.embedding)).map { ($0 + $1) / 2 }
        let merged = Voiceprint(name: target, embedding: normalized(average))
        return voiceprints.compactMap { voice in
            if voice.name == name { return nil }
            return voice.name == target ? merged : voice
        }
    }

    private static func normalized(_ vector: [Float]) -> [Float] {
        let length = vector.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot()
        return length > 0 ? vector.map { $0 / length } : vector
    }
}
