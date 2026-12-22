/// Where a take begun in a count-in answers the song: where the song
/// comes in, and where the take is kept from.
public struct CountedIn: Equatable, Sendable {
    /// The song frame the count-in brings the song in at: a take stopped
    /// before it holds none of the song.
    public let songComesIn: Int
    /// The song frame the take is kept from: the count-in's last beat,
    /// where a pickup or an early strum is played, or where the song comes
    /// in, if that is sooner.
    public let keptFrom: Int

    /// A take begun with no count-in under way.
    public static let none = CountedIn(songComesIn: 0, keptFrom: 0)

    /// A take begun in `countIn`, counting in to song frame `entry` at
    /// `speed`: kept from the count-in's last click, on the song's grid,
    /// but never from after the song came in. A count-in counts in to the
    /// first beat found at or after the entry, so where that beat is more
    /// than one away (an intro with no steady beat, a stretch with none
    /// found), its last clicks play over the song, and what was played
    /// from the entry on is the person's.
    public init(_ countIn: CountIn, to entry: Int, atSpeed speed: Double) {
        let lastBeat = countIn.songFrame(ofLastClickCountingInTo: entry, atSpeed: speed)
        self.init(songComesIn: entry, keptFrom: max(0, min(entry, lastBeat)))
    }

    private init(songComesIn: Int, keptFrom: Int) {
        self.songComesIn = songComesIn
        self.keptFrom = keptFrom
    }
}

/// A recording as the input heard it, placed against the song, before its
/// sound is brought to the song's rate.
public struct Recording: Sendable {
    private let samples: [Float]
    private let sampleRate: Double
    private let songRate: Double
    private let sourceStart: Int
    private let speed: Double
    /// Where a take begun in a count-in answers the song: what it heard
    /// before the count-in's last beat answers none of it.
    private let countedIn: CountedIn
    /// The song frame the take ends at, where it was recorded past.
    private var end: Int?

    /// `samples` the input heard at `sampleRate`, the first played against
    /// song frame `sourceStart` of a song at `songRate`, playing at `speed`,
    /// begun in the count-in `countedIn` says. Nil where it holds none of
    /// the song: nothing was heard, or it stopped before the song came in.
    public init?(
        samples: [Float], sampleRate: Double, songRate: Double, sourceStart: Int, speed: Double,
        countedIn: CountedIn = .none
    ) {
        let songFrames = Double(samples.count) * songRate / sampleRate * speed
        guard !samples.isEmpty, Double(sourceStart) + songFrames > Double(countedIn.songComesIn)
        else { return nil }
        self.samples = samples
        self.sampleRate = sampleRate
        self.songRate = songRate
        self.sourceStart = sourceStart
        self.speed = speed
        self.countedIn = countedIn
    }

    /// The song frame the take answers the song from.
    private var songStart: Int { max(sourceStart, countedIn.songComesIn) }

    /// The recording ending at song frame `end`, where the pass of the
    /// loop it answers ended: what was recorded since came round the loop
    /// again. Nil where it answers none of the song before then.
    public func ending(at end: Int) -> Recording? {
        guard songStart < end else { return nil }
        var ended = self
        ended.end = end
        return ended
    }

    /// Seconds a cut fades over, in or out: short enough to keep a
    /// strum's attack, long enough not to click.
    private static let fadeSeconds = 0.010

    /// The take, its sound at the song's rate: work for off the main actor,
    /// as a long take takes a while to convert. Faded in and out where it
    /// is cut: at the count-in's last beat or the song's first frame, and
    /// at its end.
    public func take() -> Take {
        let fade = Int((songRate * Self.fadeSeconds).rounded())
        let take = Take(
            samples: Take.resampled(samples, from: sampleRate, to: songRate),
            sourceStart: sourceStart, speed: speed, fadingInOver: fade
        ).starting(at: countedIn.keptFrom, fadingInOver: fade)
        return end.map { take.ending(at: $0, fadingOutOver: fade) } ?? take
    }
}
