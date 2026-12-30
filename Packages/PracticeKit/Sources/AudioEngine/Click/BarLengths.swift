/// How long a bar of a song lasts where in it: the song's bar, from its
/// tempo, where the beats found keep the song's pace, and longer or
/// shorter where they come further apart or closer together, as in a part
/// played in half time or a song that speeds up. "Within a bar" measures
/// by it where a part lies.
public struct BarLengths: Equatable, Sendable {
    private let songBarSeconds: Double
    private let beats: [Double]
    /// The beats' spacing across the whole song; nil with under two.
    private let songBeatSeconds: Double?

    /// The bars of a song whose bar lasts `songBarSeconds` by its tempo,
    /// its beats found at `beats` seconds, in order: none where none
    /// were found.
    public init(songBarSeconds: Double, beats: [Double]) {
        self.songBarSeconds = songBarSeconds
        self.beats = beats
        songBeatSeconds =
            beats.count > 1 ? (beats[beats.count - 1] - beats[0]) / Double(beats.count - 1) : nil
    }

    /// How long a bar lasts over `range` of the song: the song's bar, as
    /// far apart as the beats there come against the whole song's, from
    /// the last beat at or before its start to the first at or after its
    /// end, so a stretch shorter than a beat measures by the two around
    /// it. The song's bar outside the beats, or with none found.
    public func seconds(over range: ClosedRange<Double>) -> Double {
        guard let songBeatSeconds, songBeatSeconds > 0,
            let before = beats.lastIndex(where: { $0 <= range.lowerBound }),
            let after = beats.firstIndex(where: { $0 >= range.upperBound }), after > before
        else { return songBarSeconds }
        let spacing = (beats[after] - beats[before]) / Double(after - before)
        return songBarSeconds * spacing / songBeatSeconds
    }
}
