/// How long a bar of a song lasts where in it: the song's bar, from its
/// tempo, where the beats found keep the song's pace, and longer or
/// shorter where they come further apart or closer together, where the
/// band slows down or speeds up. "Within a bar" measures by it where a
/// part lies.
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
    /// end. A stretch shorter than a bar measures over a bar around its
    /// middle, so one between two beats a swung eighth apart measures by
    /// the bar's beats, not those two. At the song's ends, past the first
    /// beat or the last, it measures by the beats nearest; with none
    /// found, the song's bar.
    public func seconds(over range: ClosedRange<Double>) -> Double {
        guard let songBeatSeconds, songBeatSeconds > 0, beats.count > 1 else {
            return songBarSeconds
        }
        let measured = Self.widened(range, toAtLeast: songBarSeconds)
        var before = beats.lastIndex { $0 <= measured.lowerBound } ?? 0
        var after = beats.firstIndex { $0 >= measured.upperBound } ?? beats.count - 1
        if after <= before {
            before = min(before, beats.count - 2)
            after = before + 1
        }
        let spacing = (beats[after] - beats[before]) / Double(after - before)
        return songBarSeconds * spacing / songBeatSeconds
    }

    /// How long the bar before `seconds` lasts, where it lies: a part's
    /// lead-in, measured from the beats before the part.
    public func seconds(before seconds: Double) -> Double {
        self.seconds(over: seconds - songBarSeconds...seconds)
    }

    /// How long the bar after `seconds` lasts, where it lies: a part's
    /// landing, measured from the beats after the part.
    public func seconds(after seconds: Double) -> Double {
        self.seconds(over: seconds...seconds + songBarSeconds)
    }

    /// `range`, or, shorter than `length`, `length` around its middle.
    private static func widened(
        _ range: ClosedRange<Double>, toAtLeast length: Double
    ) -> ClosedRange<Double> {
        guard range.upperBound - range.lowerBound < length else { return range }
        let middle = (range.lowerBound + range.upperBound) / 2
        return middle - length / 2...middle + length / 2
    }
}
