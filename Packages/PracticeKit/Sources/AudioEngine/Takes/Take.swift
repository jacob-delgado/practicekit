@preconcurrency import AVFoundation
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
    /// `sourceStart`. One begun before the song, as one recorded from a
    /// count-in's first click is, keeps only what answers the song: from
    /// the sample played against its first frame.
    public init(samples: [Float], sourceStart: Int, speed: Double, id: UUID = UUID()) {
        let early = sourceStart < 0 ? Int((Double(-sourceStart) / speed).rounded()) : 0
        self.id = id
        self.samples = Array(samples.dropFirst(early))
        self.sourceStart = max(0, sourceStart)
        self.speed = speed
    }

    /// The song frames the take covers.
    public var sourceRange: Range<Int> {
        sourceStart..<sourceStart + Int((Double(samples.count) * speed).rounded())
    }

    /// The take up to song frame `end`: what answers the song from there
    /// on, as a take recorded past its loop's end has, left out.
    public func ending(at end: Int) -> Take {
        let kept = max(0, frame(answering: end))
        return Take(
            samples: Array(samples.prefix(kept)), sourceStart: sourceStart, speed: speed, id: id)
    }

    /// The take from song frame `start` on: what it heard before then,
    /// as one counted in to the song midway heard the count-in, answers
    /// none of the song, and is left out. One begun after `start` is kept
    /// whole.
    public func starting(at start: Int) -> Take {
        let early = frame(answering: start)
        guard early > 0 else { return self }
        return Take(
            samples: Array(samples.dropFirst(early)), sourceStart: start, speed: speed, id: id)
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

extension Take {
    /// `samples` at `rate` instead of `source`, by Apple's sample-rate
    /// converter; unchanged when the rates match.
    public static func resampled(
        _ samples: [Float], from source: Double, to rate: Double
    )
        -> [Float]
    {
        guard source != rate, !samples.isEmpty,
            let from = AVAudioFormat(standardFormatWithSampleRate: source, channels: 1),
            let to = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
            let converter = AVAudioConverter(from: from, to: to),
            let input = AVAudioPCMBuffer(
                pcmFormat: from, frameCapacity: AVAudioFrameCount(samples.count)),
            let output = AVAudioPCMBuffer(
                pcmFormat: to,
                frameCapacity: AVAudioFrameCount(Double(samples.count) * rate / source) + 64),
            let channel = input.floatChannelData?[0]
        else { return samples }
        input.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { channel.update(from: base, count: source.count) }
        }
        nonisolated(unsafe) var fed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if fed {
                status.pointee = .endOfStream
                return nil
            }
            fed = true
            status.pointee = .haveData
            return input
        }
        guard error == nil, let data = output.floatChannelData?[0] else { return samples }
        return Array(UnsafeBufferPointer(start: data, count: Int(output.frameLength)))
    }
}

/// The takes to play along with the song, handed to the render thread. A
/// new list replaces the old one; whoever hands them over keeps each list
/// alive until the render thread has taken a later one, so the render
/// thread only ever drops a reference and never frees memory. Lists share
/// their takes, so a new list costs a few references, not their sound.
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
