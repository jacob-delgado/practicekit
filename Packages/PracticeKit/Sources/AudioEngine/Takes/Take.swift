@preconcurrency import AVFoundation
import Audio
import Foundation
import PracticeVocabulary
import Theory

/// A recording of the person playing along: mono samples at the song's
/// rate, placed by the song frame its first sample answers, and the speed
/// and pitch the song played at, since the take is in real time.
public final class Take: Sendable, Identifiable {
    /// The identity, for keeping and naming takes.
    public let id: UUID
    /// The take's sound, at the song's sample rate.
    public let samples: [Float]
    /// The song frame the first sample was played against.
    public let sourceStart: Int
    /// The speed the song played at while recording; 1 is as recorded.
    public let speed: Double
    /// The pitch the song played at while recording: its Key, and Match
    /// Your Tuner's pull.
    public let pitch: PlayedPitch

    /// A take of `samples`, recorded at `speed` from song frame
    /// `sourceStart`. One begun before the song, as one recorded from a
    /// count-in's first click is, keeps only what answers the song: from
    /// the sample played against its first frame, faded in from silence
    /// over `fadeFrames`, so a string still ringing there doesn't start
    /// it with a click.
    public init(
        samples: [Float], sourceStart: Int, speed: Double, pitch: PlayedPitch = .asRecorded,
        fadingInOver fadeFrames: Int = 0, id: UUID = UUID()
    ) {
        let early = sourceStart < 0 ? Int((Double(-sourceStart) / speed).rounded()) : 0
        self.id = id
        let kept = Array(samples.dropFirst(early))
        self.samples = early > 0 ? Self.fadedIn(kept, over: fadeFrames) : kept
        self.sourceStart = max(0, sourceStart)
        self.speed = speed
        self.pitch = pitch
    }

    /// The song frames the take covers.
    public var sourceRange: Range<Int> {
        sourceStart..<sourceStart + Int((Double(samples.count) * speed).rounded())
    }

    /// The take up to song frame `end`: what answers the song from there
    /// on, as a take recorded past its loop's end has, left out, and what
    /// is kept faded out to silence over its last `fadeFrames`, so a
    /// string ringing on doesn't end it with a click.
    public func ending(at end: Int, fadingOutOver fadeFrames: Int) -> Take {
        let kept = max(0, frame(answering: end))
        guard kept < samples.count else { return self }
        return Take(
            samples: Self.fadedOut(Array(samples.prefix(kept)), over: fadeFrames),
            sourceStart: sourceStart, speed: speed, pitch: pitch, id: id)
    }

    /// The take from song frame `start` on, faded in from silence over
    /// `fadeFrames`: what it heard before then answers none of the song,
    /// as the count-in before its last beat, and is left out. One begun
    /// after `start` is kept whole.
    public func starting(at start: Int, fadingInOver fadeFrames: Int) -> Take {
        let early = frame(answering: start)
        guard early > 0 else { return self }
        return Take(
            samples: Self.fadedIn(Array(samples.dropFirst(early)), over: fadeFrames),
            sourceStart: start, speed: speed, pitch: pitch, id: id)
    }

    /// `samples` rising from silence over their first `frames`.
    private static func fadedIn(_ samples: [Float], over frames: Int) -> [Float] {
        var faded = samples
        for index in 0..<min(max(frames, 0), faded.count) {
            faded[index] *= Float(index) / Float(frames)
        }
        return faded
    }

    /// `samples` falling to silence over their last `frames`.
    private static func fadedOut(_ samples: [Float], over frames: Int) -> [Float] {
        var faded = samples
        for fromTheEnd in 0..<min(max(frames, 0), faded.count) {
            faded[faded.count - 1 - fromTheEnd] *= Float(fromTheEnd) / Float(frames)
        }
        return faded
    }

    /// The take's frame that answers song frame `source`.
    func frame(answering source: Int) -> Int {
        Int((Double(source - sourceStart) / speed).rounded())
    }

    /// Whether the take plays along with the song at `speed`, moved
    /// `transpose`: a take is in real time, so it fits the song only at
    /// the speed it was recorded at, and within what a tuner calls in
    /// tune of the pitch (``Theory/InTune/cents``). The speed is set, so
    /// it matches exactly; the pitch carries a measure, which Import
    /// Again of another copy of the recording may find a cent apart.
    func fits(speed other: Double, transpose: Semitones) -> Bool {
        isAt(speed: other) && abs(transpose.value - pitch.semitones) * 100 < InTune.cents
    }

    /// Whether the take was recorded at `other`, the speed a person sets.
    func isAt(speed other: Double) -> Bool {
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

    /// The take heard at song frame `source` at `speed`, moved
    /// `transpose`, if any, and its frame there.
    func take(
        at source: Int, speed: Double, transpose: Semitones
    ) -> (index: Int, frame: Int)? {
        for index in takes.indices.reversed() {
            let take = takes[index]
            if take.fits(speed: speed, transpose: transpose), take.sourceRange.contains(source) {
                return (index, take.frame(answering: source))
            }
        }
        return nil
    }
}
