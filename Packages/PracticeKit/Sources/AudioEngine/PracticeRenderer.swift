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

    /// Samples per second of the stems and the output.
    public let sampleRate: Double

    private let bank: StemBank
    private var transport: Transport
    private let stretcher: TimeStretcher
    private let scratch: [UnsafeMutableBufferPointer<Float>]
    private var scratchPointers: [UnsafePointer<Float>?]
    private var outputPointers: [UnsafeMutablePointer<Float>?] = [nil, nil]
    private var pendingInput = 0.0
    private var appliedSeek = 0
    private var appliedLoop: Range<Int>?

    /// The next source frame to be read.
    public var position: Int { transport.position }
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
        let capacity = Int(Double(Self.maximumBlockFrames) * SpeedTrainer.speedRange.upperBound) + 2
        scratch = (0..<2).map { _ in
            let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: capacity)
            buffer.initialize(repeating: 0)
            return buffer
        }
        scratchPointers = scratch.map { UnsafePointer($0.baseAddress) }
    }

    deinit {
        scratch.forEach { $0.deallocate() }
    }

    /// Fills `destination` with the next block of audio under `control`.
    public func render(_ control: PlaybackControl, into destination: StereoDestination) {
        destination.left.update(repeating: 0)
        destination.right.update(repeating: 0)
        apply(control)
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
        if transport.isAtEnd {
            halt = .endOfSong
        } else if let passes = control.stopAfterPasses, transport.loop != nil,
            transport.completedLoopPasses >= passes
        {
            halt = .passesDone
        }
    }

    /// Mixes the next `frames` source frames into the scratch buffers.
    private func mixSource(frames: Int, settings: MixSettings) {
        for buffer in scratch { buffer[0..<frames].update(repeating: 0) }
        var written = 0
        transport.advance(by: frames) { range in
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
        }
    }

    /// Applies what changed since the last block: a new seek, loop or pitch.
    private func apply(_ control: PlaybackControl) {
        if let seek = control.seek, seek.generation != appliedSeek {
            appliedSeek = seek.generation
            if (try? transport.seek(to: seek.frame)) != nil {
                stretcher.reset()
                halt = transport.isAtEnd ? .endOfSong : nil
            }
        }
        if control.stopAfterPasses != appliedStopAfter {
            appliedStopAfter = control.stopAfterPasses
            if halt == .passesDone { halt = nil }
        }
        if control.loop != appliedLoop {
            appliedLoop = control.loop
            if halt == .passesDone { halt = nil }
            if let loop = control.loop {
                try? transport.setLoop(loop)
            } else {
                transport.clearLoop()
            }
        }
        if control.transpose != stretcher.transpose { stretcher.transpose = control.transpose }
    }
}
