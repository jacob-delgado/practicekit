import Foundation

/// A recording of the person playing along: mono samples at the song's
/// rate, placed by the song frame its first sample answers, and the speed
/// the song played at, since the take is in real time.
public final class Take: Sendable, Identifiable {
    /// The identity, for keeping and naming takes.
    public let id: UUID
    /// The take's sound, at the song's sample rate.
    public let samples: [Float]
    /// The song frame the first sample was played against.
    public let sourceStart: Int
    /// The speed the song played at while recording; 1 is as recorded.
    public let speed: Double

    /// A take of `samples`, recorded at `speed` from song frame
    /// `sourceStart`.
    public init(samples: [Float], sourceStart: Int, speed: Double, id: UUID = UUID()) {
        self.id = id
        self.samples = samples
        self.sourceStart = sourceStart
        self.speed = speed
    }

    /// The song frames the take covers.
    public var sourceRange: Range<Int> {
        sourceStart..<sourceStart + Int((Double(samples.count) * speed).rounded())
    }

    /// The take's frame that answers song frame `source`.
    func frame(answering source: Int) -> Int {
        Int((Double(source - sourceStart) / speed).rounded())
    }

    /// Whether the take plays along at `speed`: a take is in real time, so
    /// it fits the song only at the speed it was recorded at.
    func fits(speed other: Double) -> Bool {
        abs(other - speed) < 0.0005
    }
}

/// The takes to play along with the song, handed to the render thread. A
/// new list replaces the old one; whoever hands them over keeps every list
/// it handed over alive, so the render thread only ever drops a reference
/// and never frees memory.
public final class TakeList: Sendable {
    let takes: [Take]

    /// The takes to play; where they overlap, the later one is heard.
    public init(_ takes: [Take]) {
        self.takes = takes
    }

    /// The take heard at song frame `source` at `speed`, if any, and its
    /// frame there.
    func take(at source: Int, speed: Double) -> (index: Int, frame: Int)? {
        for index in takes.indices.reversed() {
            let take = takes[index]
            if take.fits(speed: speed), take.sourceRange.contains(source) {
                return (index, take.frame(answering: source))
            }
        }
        return nil
    }
}
