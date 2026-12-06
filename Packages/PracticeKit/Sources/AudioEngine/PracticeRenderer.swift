import Audio
import Library
import Stretch

/// Produces the player's audio, one block at a time: applies the latest
/// ``PlaybackControl``, reads the next source ranges from the ``Transport``,
/// mixes the stems and runs the mix through the time-stretcher.
///
/// Owned by the audio render thread. ``render(_:into:)`` never allocates or
/// locks: every buffer is allocated once, here.
public final class PracticeRenderer {
    /// Why a renderer could not be built.
    public enum Failure: Error, Equatable {
        /// A stem is missing, empty, or differs from the others in length or rate.
        case stemsDoNotMatch
    }

    /// The largest block ``render(_:into:)`` accepts.
    public static let maximumBlockFrames = 4_096

    /// The slowest and fastest the renderer plays; its buffers hold a
    /// block's input at the fastest.
    public static let speedRange = 0.25...2.0

    /// How many source ranges a block keeps for placing the click and the
    /// takes: a loop wrapping inside the block starts another.
    private static let readSlots = 8

    /// The fewest frames a loop plays: a block at the fastest speed then
    /// wraps it few enough times for every pass to keep its click and takes.
    public static let shortestLoop = Int(
        (Double(maximumBlockFrames) * speedRange.upperBound / Double(readSlots - 1)).rounded(.up))

    /// `loop` as the renderer plays it in a song `length` frames long: at
    /// least ``shortestLoop`` frames, ending no later than the song.
    public static func playable(_ loop: Range<Int>, in length: Int) -> Range<Int> {
        guard loop.count < shortestLoop else { return loop }
        let upper = min(length, max(loop.upperBound, loop.lowerBound + shortestLoop))
        return max(0, min(loop.lowerBound, upper - shortestLoop))..<upper
    }

    /// `speed` as the renderer can play it: within ``speedRange``, and as
    /// recorded when it isn't a number at all.
    public static func playable(_ speed: Double) -> Double {
        guard speed.isFinite else { return 1 }
        return min(max(speed, speedRange.lowerBound), speedRange.upperBound)
    }

    /// Samples per second of the stems and the output.
    public let sampleRate: Double

    private let bank: StemBank
    private var transport: Transport
    private let stretcher: TimeStretcher
    private let scratch: [UnsafeMutableBufferPointer<Float>]
    private var scratchPointers: [UnsafePointer<Float>?]
    private var outputPointers: [UnsafeMutablePointer<Float>?] = [nil, nil]
    private var pendingInput = 0.0
    /// The generation of the latest seek taken up.
    public private(set) var appliedSeekGeneration = 0
    private var appliedLoop: Range<Int>?
    private var click: SongClick
    private var voice = TakeVoice()
    private var focus: BandFocus
    /// The source ranges read this block and where each began in the block's
    /// input, for placing the song's click; room for a loop wrapping twice.
    private var reads = [(range: Range<Int>, offset: Int)](repeating: (0..<0, 0), count: readSlots)
    private var readCount = 0

    /// The next source frame to be read.
    public var position: Int { transport.position }
    /// The song's length in frames.
    public var length: Int { transport.length }
    /// This block's first source frame and the output frame (from the
    /// block's start, through the stretcher's delay) where it is heard: for
    /// placing a recording against the song. Nil when nothing was read.
    public private(set) var heard: (outputFrame: Int, source: Int)?
    /// Times playback has wrapped around the loop.
    public var completedLoopPasses: Int { transport.completedLoopPasses }
    /// Why playback stopped by itself, while it stays stopped.
    public enum Halt: Equatable, Sendable {
        /// It ran off the end of the song; a seek starts it again.
        case endOfSong
        /// The loop played the chosen number of times; a new loop, a seek
        /// or a new number of passes starts it again.
        case passesDone
    }

    /// Why playback stopped by itself, or nil while it can play. One value,
    /// so it is never at the song's end and done with its passes at once.
    public private(set) var halt: Halt?
    private var appliedStopAfter: Int?

    /// A renderer over the four stems, which must match in length and rate.
    public init(stems: [Stem: AudioSamples]) throws(Failure) {
        guard let bank = StemBank(stems), let rate = stems[.drums]?.sampleRate,
            let transport = try? Transport(length: bank.frames)
        else { throw .stemsDoNotMatch }
        self.bank = bank
        self.transport = transport
        sampleRate = rate
        stretcher = TimeStretcher(channels: 2, sampleRate: rate)
        let capacity = Int(Double(Self.maximumBlockFrames) * Self.speedRange.upperBound) + 2
        scratch = (0..<2).map { _ in
            let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: capacity)
            buffer.initialize(repeating: 0)
            return buffer
        }
        scratchPointers = scratch.map { UnsafePointer($0.baseAddress) }
        click = SongClick(sampleRate: rate)
        focus = BandFocus(sampleRate: rate)
    }

    /// Whether the song's beats are in, for its click.
    public var hasBeats: Bool { click.beats != nil }

    /// Hands over the song's beats for its click; called on the render
    /// thread with a list that is never replaced.
    public func use(_ beats: BeatList) {
        click.use(beats)
    }

    /// Hands over the takes to play along; called on the render thread with
    /// a list its sender keeps alive.
    public func use(_ takes: TakeList) {
        voice.use(takes)
    }

    deinit {
        scratch.forEach { $0.deallocate() }
    }

    /// Fills `destination` with the next block of audio under `control`,
    /// at a speed it can play whatever `control` asks: a speed of 0 would
    /// divide by zero, and one past the fastest overrun the buffers.
    public func render(_ control: PlaybackControl, into destination: StereoDestination) {
        var control = control
        control.speed = Self.playable(control.speed)
        destination.left.update(repeating: 0)
        destination.right.update(repeating: 0)
        apply(control)
        heard = nil
        guard control.isPlaying, halt == nil else { return }
        let frames = min(destination.left.count, destination.right.count, Self.maximumBlockFrames)
        pendingInput += Double(frames) * control.speed
        let inputFrames = Int(pendingInput)
        pendingInput -= Double(inputFrames)
        mixSource(frames: inputFrames, settings: control.mix)
        outputPointers[0] = destination.left.baseAddress
        outputPointers[1] = destination.right.baseAddress
        stretcher.process(
            input: scratchPointers, inputFrames: inputFrames, output: outputPointers,
            outputFrames: frames)
        // After the stretcher, so the band is what is heard, whatever the
        // key; before the click and takes, which stay whole.
        focus.process(destination, frames: frames, band: control.focus)
        mixAlong(control, inputFrames: inputFrames, into: destination, frames: frames)
        if transport.isAtEnd {
            halt = .endOfSong
        } else if let passes = control.stopAfterPasses, transport.loop != nil,
            transport.completedLoopPasses >= passes
        {
            halt = .passesDone
        }
    }

    /// What plays along with the song in the same block, placed through the
    /// stretcher's delay: the song's click, then the takes. Also notes where
    /// this block's first frame is heard, for placing a recording.
    private func mixAlong(
        _ control: PlaybackControl, inputFrames: Int, into destination: StereoDestination,
        frames: Int
    ) {
        // The song's sound comes out of the stretcher this many frames late.
        let delay = Int(Double(stretcher.inputLatency) / control.speed) + stretcher.outputLatency
        let block = SongClick.Block(inputFrames: inputFrames, outputFrames: frames)
        if control.clickVolume > 0 {
            for index in 0..<readCount {
                click.schedule(
                    source: reads[index].range, inputOffset: reads[index].offset, block: block,
                    delay: delay, beatsPerBar: control.beatsPerBar)
            }
            click.render(into: destination, frames: frames, volume: control.clickVolume)
        }
        if readCount > 0, inputFrames > 0 {
            heard = (
                Int(Double(reads[0].offset) * Double(frames) / Double(inputFrames)) + delay,
                reads[0].range.lowerBound
            )
        }
        if voice.takes != nil {
            for index in 0..<readCount {
                voice.schedule(
                    source: reads[index].range, inputOffset: reads[index].offset, block: block,
                    delay: delay, speed: control.speed)
            }
            voice.render(into: destination, frames: frames, volume: control.takeVolume)
        }
    }

    /// Mixes the next `frames` source frames into the scratch buffers.
    private func mixSource(frames: Int, settings: MixSettings) {
        for buffer in scratch { buffer[0..<frames].update(repeating: 0) }
        var written = 0
        readCount = 0
        transport.advance(
            by: frames,
            read: { range in
                if readCount < reads.count {
                    reads[readCount] = (range, written)
                    readCount += 1
                }
                let destination = StereoDestination(
                    left: UnsafeMutableBufferPointer(
                        rebasing: scratch[0][written..<written + range.count]),
                    right: UnsafeMutableBufferPointer(
                        rebasing: scratch[1][written..<written + range.count]))
                for stem in Stem.allCases {
                    StemMixer.accumulate(
                        bank.source(stem, range), into: destination,
                        gain: settings.effectiveGain(of: stem), placement: settings[stem].placement)
                }
                written += range.count
            },
            // A rest between passes is silence: the scratch is already zeroed.
            rest: { written += $0 })
    }

    /// Applies what changed since the last block: a new seek, loop or pitch.
    private func apply(_ control: PlaybackControl) {
        if let seek = control.seek, seek.generation != appliedSeekGeneration {
            appliedSeekGeneration = seek.generation
            if (try? transport.seek(to: seek.frame)) != nil {
                stretcher.reset()
                click.reset()
                voice.reset()
                halt = transport.isAtEnd ? .endOfSong : nil
            }
        }
        if control.stopAfterPasses != appliedStopAfter {
            appliedStopAfter = control.stopAfterPasses
            if halt == .passesDone { halt = nil }
        }
        transport.restBetweenPasses = control.loopRest
        if control.loop != appliedLoop {
            appliedLoop = control.loop
            if halt == .passesDone { halt = nil }
            if let loop = control.loop {
                try? transport.setLoop(Self.playable(loop, in: transport.length))
            } else {
                transport.clearLoop()
            }
        }
        if control.transpose != stretcher.transpose { stretcher.transpose = control.transpose }
    }
}
