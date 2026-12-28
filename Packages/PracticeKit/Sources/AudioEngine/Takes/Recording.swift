import Audio
import Foundation
import PracticeVocabulary

/// Where a take begun in a count-in answers the song: where the song
/// comes in, and where the take is kept from.
public struct CountedIn: Equatable, Sendable {
    /// The song frame the count-in brings the song in at: a take stopped
    /// before it holds none of the song.
    public let songComesIn: Int
    /// The song frame the take is kept from: the count-in's last beat,
    /// where a pickup or an early strum is played, or where the song comes
    /// in, if that is sooner, or where an earlier take heard along ends in
    /// that beat, if that is later.
    public let keptFrom: Int

    /// A take begun with no count-in under way.
    public static let none = CountedIn(songComesIn: 0, keptFrom: 0)

    /// A take begun in `countIn`, counting in to song frame `entry` at
    /// `speed`, moved `transpose`, with `takes` played along: kept from
    /// the count-in's last click, on the song's grid, but never from after
    /// the song came in, nor from before the end of an earlier take that
    /// plays along there and ends in that beat.
    ///
    /// A count-in counts in to the first beat found at or after the
    /// entry, so where that beat is more than one away (an intro with no
    /// steady beat, a stretch with none found), its last clicks play over
    /// the song, and what was played from the entry on is the person's.
    /// Where takes overlap, the later is heard, so a take kept from the
    /// last beat would cover an earlier one's last strum, ringing into
    /// that beat, with what the input heard over the click.
    public init(
        _ countIn: CountIn, to entry: Int, atSpeed speed: Double,
        transpose: Semitones = Semitones(0), alongWith takes: TakeList
    ) {
        let lastBeat = countIn.songFrame(ofLastClickCountingInTo: entry, atSpeed: speed)
        let beatBefore = max(0, min(entry, lastBeat))
        let earlierEnd = takes.latestEnd(
            atSpeed: speed, transpose: transpose, within: beatBefore..<entry)
        self.init(
            songComesIn: entry, keptFrom: min(entry, max(beatBefore, earlierEnd ?? beatBefore)))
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
    private let pitch: PlayedPitch
    /// Where a take begun in a count-in answers the song: what it heard
    /// before it is kept from answers none of it.
    private let countedIn: CountedIn
    /// The song frame the take ends at, where it was recorded past.
    private var end: Int?

    /// `samples` the input heard at `sampleRate`, the first played against
    /// song frame `sourceStart` of a song at `songRate`, playing at `speed`
    /// and `pitch`, begun in the count-in `countedIn` says. Nil where it
    /// holds none of the song: nothing was heard, or it stopped before the
    /// song came in.
    public init?(
        samples: [Float], sampleRate: Double, songRate: Double, sourceStart: Int, speed: Double,
        pitch: PlayedPitch = .asRecorded, countedIn: CountedIn = .none
    ) {
        let songFrames = Double(samples.count) * songRate / sampleRate * speed
        guard !samples.isEmpty, Double(sourceStart) + songFrames > Double(countedIn.songComesIn)
        else { return nil }
        self.samples = samples
        self.sampleRate = sampleRate
        self.songRate = songRate
        self.sourceStart = sourceStart
        self.speed = speed
        self.pitch = pitch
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

    /// The take, `id`, its sound at the song's rate: work for off the main
    /// actor, as a long take takes a while to convert. Faded in and out
    /// where it is cut: at the count-in's last beat or the song's first
    /// frame, and at its end. Made again with the same `id`, it is the
    /// same take, so a save tried again replaces its own sound.
    public func take(id: UUID = UUID()) -> Take {
        let fade = Int((songRate * Self.fadeSeconds).rounded())
        let take = Take(
            samples: Take.resampled(samples, from: sampleRate, to: songRate),
            sourceStart: sourceStart, speed: speed, pitch: pitch, fadingInOver: fade, id: id
        ).starting(at: countedIn.keptFrom, fadingInOver: fade)
        return end.map { take.ending(at: $0, fadingOutOver: fade) } ?? take
    }
}

extension TakeList {
    /// The latest end among the takes that play along at `speed`, moved
    /// `transpose`, and cover some of `frames`; nil where none does.
    fileprivate func latestEnd(
        atSpeed speed: Double, transpose: Semitones, within frames: Range<Int>
    ) -> Int? {
        takes.filter {
            $0.fits(speed: speed, transpose: transpose) && $0.sourceRange.overlaps(frames)
        }
        .map(\.sourceRange.upperBound).max()
    }
}
