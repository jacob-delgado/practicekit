import Audio
import Library
import PracticeVocabulary
import Stretch

/// Produces the player's audio, one block at a time: applies the latest
/// ``PlaybackControl``, reads the next source ranges from the ``Transport``,
/// mixes the stems and runs the mix through the time-stretcher. It also
/// keeps where each stretch it read sounds, through the stretcher's delay,
/// so it can say which song frame is heard (``playhead(framesBehind:)``).
///
/// Owned by the audio render thread. ``render(_:into:)`` never allocates or
/// locks: every buffer is allocated once, here.
public final class PracticeRenderer {
    /// Samples per second of the stems and the output.
    public let sampleRate: Double

    private let bank: StemBank
    private var transport: Transport
    private let stretcher: TimeStretcher
    private let scratch: [UnsafeMutableBufferPointer<Float>]
    private var scratchPointers: [UnsafePointer<Float>?]
    private var outputPointers: [UnsafeMutablePointer<Float>?] = [nil, nil]
    /// The output's gain, eased toward full or silence a frame at a time.
    private var fade: Fade
    /// A few milliseconds of where the song was before a jump, fading out
    /// under the start of where it jumped to.
    private let tail: JumpTail
    private var pendingInput = 0.0
    /// Where each stretch read sounds, for the playhead.
    private var timeline = HeardTimeline(capacity: 128)
    /// Output frames the stretcher has played; a pause plays none.
    private var emitted = 0
    /// Whether the latest block played, rather than paused or stopped.
    private var isSounding = false
    /// Whether the stretcher must be set at the transport's position before
    /// it plays: at the start, after a jump, and after stopping by itself.
    private var needsJump = true
    /// How many of this block's reads, and how many input frames, set the
    /// stretcher at a jump before the block's own input.
    private var jumpReads = 0
    private var jumpFrames = 0
    /// The generation of the latest seek taken up.
    public private(set) var appliedSeekGeneration = 0
    /// The ``PlaybackControl/passesGeneration`` of the latest loop and
    /// stop-after taken up.
    public private(set) var appliedPassesGeneration = 0
    private var appliedLoop: Range<Int>?
    private var click: SongClick
    /// The song's click played on while it is paused, and the voice it
    /// sounds through.
    private var playedOn = ClickPlayedOn.silent
    private var playedOnClick: SongClick
    /// Every output frame put out, paused or playing; and the one the
    /// click played on last clicked through, its clicks heard until a
    /// listener reaches it.
    private var framesPutOut = 0
    private var playedOnClickedThrough = Int.min
    private var countIn: CountInVoice
    private var voice = TakeVoice()
    private var focus: BandFocus
    /// The source ranges read this block, where each began in its input
    /// (a jump's or the block's own), the loop's passes before it, and
    /// whether it ends one: for placing the click, the takes and the
    /// playhead. Room for a loop wrapping in a jump and in the block.
    private var reads: [Read]
    private var readCount = 0

    /// The song's length in frames.
    public var length: Int { transport.length }
    /// This block's first source frame and the output frame (from the
    /// block's start, through the stretcher's delay) where it is heard: for
    /// placing a recording against the song. Nil when nothing was read.
    public private(set) var heard: (outputFrame: Int, source: Int)?
    /// Times the loop has wrapped by the frame heard.
    public var completedLoopPasses: Int { playhead().completedPasses }

    /// What a listener `framesBehind` output frames behind the end of the
    /// latest block hears: the song frame, and how fast it moves. A start
    /// or a jump is heard from the next output frame; a stretch read is
    /// heard after the stretcher's delay. While paused or stopped, the last
    /// frame played, standing still.
    public func playhead(framesBehind: Int = 0) -> Playhead {
        guard isSounding else {
            var held = timeline.heard(at: Double(emitted))
            held.rate = 0
            return held
        }
        return timeline.heard(at: Double(emitted - framesBehind))
    }

    /// Why playback stopped by itself, or nil while it can play. One value,
    /// so it is never at the song's end and done with its passes at once.
    public private(set) var halt: Halt?
    private var appliedStopAfter: Int?

    /// A renderer over the four stems, which must match in length and rate.
    public init(stems: [Stem: AudioSamples]) throws(Failure) {
        guard let bank = StemBank(stems), let rate = stems[.drums]?.sampleRate else {
            throw .stemsDoNotMatch
        }
        do {
            transport = try Transport(length: bank.frames)
        } catch {
            throw .stemsDoNotMatch
        }
        self.bank = bank
        sampleRate = rate
        stretcher = TimeStretcher(channels: 2, sampleRate: rate)
        // A jump takes the most input at the fastest speed.
        let longestJump = stretcher.outputSeekLength(speed: Self.speedRange.upperBound)
        let capacity = max(
            Int(Double(Self.maximumBlockFrames) * Self.speedRange.upperBound) + 2, longestJump)
        reads = Array(
            repeating: Read(range: 0..<0, offset: 0, passes: 0, endsPass: false),
            count: Self.readSlots + longestJump / Self.shortestLoop + 2)
        scratch = (0..<2).map { _ in
            let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: capacity)
            buffer.initialize(repeating: 0)
            return buffer
        }
        scratchPointers = scratch.map { UnsafePointer($0.baseAddress) }
        let fadeFrames = max(1, Int(Self.fadeSeconds * rate))
        fade = Fade(frames: fadeFrames)
        tail = JumpTail(frames: fadeFrames)
        click = SongClick(sampleRate: rate)
        playedOnClick = SongClick(sampleRate: rate)
        countIn = CountInVoice(sampleRate: rate)
        focus = BandFocus(sampleRate: rate)
    }

    /// Whether the song's beats are in, for its click.
    public var hasBeats: Bool { click.beats != nil }

    /// Hands over the song's beats for its click; called on the render
    /// thread with a list that is never replaced.
    public func use(_ beats: BeatList) {
        click.use(beats)
        playedOnClick.use(beats)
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
        let blockFrames = min(
            destination.left.count, destination.right.count, Self.maximumBlockFrames)
        let tailFrames =
            isSounding && isNewJump(control) ? fadeOutBeforeJump(control, blockFrames) : 0
        defer { tail.mix(tailFrames, into: destination) }
        apply(control)
        heard = nil
        let wantsSound = control.isPlaying && halt == nil
        // Whole, after the song and its fade, like the count-in.
        defer { renderClickPlayedOn(into: destination, frames: blockFrames, control: control) }
        if wantsSound {
            handOverIfPlayingOn(control)
        } else {
            followClickPlayedOn(control)
            countIn.pause()
        }
        let counted = wantsSound ? min(countIn.framesToSong, blockFrames) : 0
        // After the song, which the fade scales, so the clicks stay whole.
        defer { if wantsSound { countIn.render(into: destination, frames: blockFrames) } }
        if counted > 0 { holdForCountIn(counted) }
        let song = destination.dropping(counted)
        guard counted < blockFrames, wantsSound || fade.isAudible else {
            if counted == 0 { isSounding = false }
            return
        }
        if !isSounding {
            timeline.resume(at: emitted)
            isSounding = true
        }
        // Stopping, play on only until faded out.
        let songFrames = blockFrames - counted
        let frames = wantsSound ? songFrames : min(songFrames, fade.framesToSilence)
        // From the count-in's end, what the song reads says where it is heard.
        if counted > 0 { heard = nil }
        play(control, frames: frames, into: song)
        fade.apply(to: song, frames: frames, up: wantsSound)
        emitted += frames
        if let played = heard, counted > 0 {
            heard = (played.outputFrame + counted, played.source)
        }
        if !wantsSound, !fade.isAudible { isSounding = false }
        haltIfPlayedOut()
    }

    /// Holds the song where it starts through `frames` of count-in, the
    /// playhead standing there; the song is heard from the count-in's end,
    /// which places a take recorded from its first click.
    private func holdForCountIn(_ frames: Int) {
        if !isSounding {
            timeline.resume(at: emitted)
            isSounding = true
        }
        heard = (countIn.framesToSong, transport.position)
        emitted += frames
    }

    /// Plays the next `frames` of the song through the stretcher into
    /// `destination`, with the click and the takes.
    private func play(_ control: PlaybackControl, frames: Int, into destination: StereoDestination)
    {
        readCount = 0
        jumpReads = 0
        if needsJump { jump(control) }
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
    }

    /// Whether `control` asks for a jump not yet made.
    private func isNewJump(_ control: PlaybackControl) -> Bool {
        control.seek.map { $0.generation != appliedSeekGeneration } ?? false
    }

    /// Plays a few milliseconds more of where the song is, fading out, into
    /// ``tail``, to lay under the start of where it jumps to: a jump then
    /// crossfades instead of clicking. Returns the frames played.
    private func fadeOutBeforeJump(_ control: PlaybackControl, _ blockFrames: Int) -> Int {
        let frames = min(fade.frames, blockFrames)
        let inputFrames = Int((Double(frames) * control.speed).rounded())
        readCount = 0
        mixSource(frames: inputFrames, settings: control.mix)
        stretcher.process(
            input: scratchPointers, inputFrames: inputFrames, output: tail.pointers,
            outputFrames: frames)
        let destination = tail.destination(frames: frames)
        focus.process(destination, frames: frames, band: control.focus)
        var fadingOut = fade
        fadingOut.apply(to: destination, frames: frames, up: false)
        return frames
    }

    /// Sets the stretcher at the transport's position, fed the song from
    /// there, so the sound starts with the next output frame at full level
    /// instead of after the stretcher's delay, fading in from silence.
    private func jump(_ control: PlaybackControl) {
        jumpFrames = stretcher.outputSeekLength(speed: control.speed)
        mixSource(frames: jumpFrames, settings: control.mix)
        jumpReads = readCount
        stretcher.outputSeek(input: scratchPointers, frames: jumpFrames)
        pendingInput = 0
        needsJump = false
    }

    /// Stops once the transport has nothing more to read and its last frame
    /// has sounded: the song's end, or the end of the loop's last pass, is
    /// heard rather than cut off by the stretcher's delay.
    private func haltIfPlayedOut() {
        guard transport.isFinished, timeline.heard(at: Double(emitted)).rate == 0 else { return }
        halt = transport.isAtEnd ? .endOfSong : .passesDone
        needsJump = true
        // Played out, so silent already: nothing to fade.
        fade.silence()
    }

    /// What plays along with the song in the same block, placed through the
    /// stretcher's delay: the song's click, then the takes. Also notes where
    /// this block's first frame is heard, for placing a recording.
    private func mixAlong(
        _ control: PlaybackControl, inputFrames: Int, into destination: StereoDestination,
        frames: Int
    ) {
        // The block's own input comes out of the stretcher this many frames
        // late; a jump's from the first frame on.
        let delay = Int(Double(stretcher.inputLatency) / control.speed) + stretcher.outputLatency
        let block = SongClick.Block(inputFrames: inputFrames, outputFrames: frames)
        let jump = SongClick.Block(
            inputFrames: jumpFrames,
            outputFrames: Int((Double(jumpFrames) / control.speed).rounded()))
        for index in 0..<readCount {
            let (shape, late) = index < jumpReads ? (jump, 0) : (block, delay)
            let read = reads[index]
            guard shape.inputFrames > 0 else { continue }
            let start = Double(read.offset) * Double(shape.outputFrames) / Double(shape.inputFrames)
            timeline.add(
                read.range, from: Double(emitted) + start + Double(late), rate: control.speed,
                passes: read.passes, endsPass: read.endsPass)
            if index == 0 { heard = (Int(start) + late, read.range.lowerBound) }
            if control.clickVolume > 0 {
                click.schedule(
                    source: read.range, inputOffset: read.offset, block: shape, delay: late,
                    control: control)
            }
            if voice.takes != nil {
                voice.schedule(
                    source: read.range, inputOffset: read.offset, block: shape, delay: late,
                    speed: control.speed)
            }
        }
        if control.clickVolume > 0 {
            click.render(into: destination, frames: frames, volume: control.clickVolume)
        }
        if voice.takes != nil {
            voice.render(into: destination, frames: frames, volume: control.takeVolume)
        }
    }

    /// Mixes the next `frames` source frames into the scratch buffers, adding
    /// each range read to ``reads``.
    private func mixSource(frames: Int, settings: MixSettings) {
        for buffer in scratch { buffer[0..<frames].update(repeating: 0) }
        var written = 0
        // The transport wraps when a read ends at the loop's end; it can't be
        // asked while it advances.
        let loopEnd = transport.loop?.upperBound
        var passes = transport.completedLoopPasses
        transport.advance(
            by: frames,
            read: { range in
                let endsPass = range.upperBound == loopEnd
                if readCount < reads.count {
                    reads[readCount] = Read(
                        range: range, offset: written, passes: passes, endsPass: endsPass)
                    readCount += 1
                }
                if endsPass { passes += 1 }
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
}

/// Taking up what the player changed since the last block.
extension PracticeRenderer {
    /// Starts or stops the click played on over the paused song, as
    /// `control` asks: only with the song's click on and its beats in.
    private func followClickPlayedOn(_ control: PlaybackControl) {
        guard control.isClickPlayedOn, control.clickVolume > 0, hasBeats else {
            playedOn.stop()
            return
        }
        playedOn.start(from: Int(timeline.heard(at: Double(emitted)).frame))
    }

    /// Adds the click played on over the paused song, as it is now, to
    /// the next `frames` of `destination`, noting how far it clicked.
    private func renderClickPlayedOn(
        into destination: StereoDestination, frames: Int, control: PlaybackControl
    ) {
        let clicks = playedOn != .silent
        playedOn.render(into: destination, frames: frames, control: control, click: &playedOnClick)
        framesPutOut += frames
        if clicks { playedOnClickedThrough = framesPutOut }
    }

    /// The beat of its bar, from 0, a listener `framesBehind` output
    /// frames behind the end of the latest block hears a count-in on,
    /// until they hear the song; nil with none under way.
    public func countInBeatHeard(framesBehind: Int = 0) -> Int? {
        countIn.beatHeard(framesBehind: framesBehind)
    }

    /// Whether a listener `framesBehind` output frames behind the end of
    /// the latest block still hears the click played on: while it clicks,
    /// and after Play until the song's own click takes over from it, as
    /// that reaches them.
    public func isClickPlayedOnHeard(framesBehind: Int = 0) -> Bool {
        playedOn != .silent || framesPutOut - framesBehind < playedOnClickedThrough
    }

    /// Play over the click played on while paused: the song starts where
    /// it was heard, waiting so its own click's first lands on the next of
    /// the click's in the same place in a bar, as a count-in with no
    /// clicks of its own, and its own click carries on from there.
    private func handOverIfPlayingOn(_ control: PlaybackControl) {
        guard playedOn.isClicking else {
            waitForClickPlayedOn(control)
            return
        }
        // A count-in asked for with Play counts the song in itself.
        guard countIn.framesToSong == 0 else {
            playedOn.stop()
            return
        }
        let (frame, rest) = whereTheSongPlaysOn(control)
        let waiting = playedOn.handOver(
            toSongAt: frame, after: rest, control: control, click: playedOnClick,
            sampleRate: sampleRate)
        do {
            try transport.seek(to: frame)
        } catch {
            Self.playOn(refusing: error)
            return
        }
        timeline.restart(at: frame, passes: transport.completedLoopPasses, output: emitted)
        needsJump = true
        fade.silence()
        click.reset()
        voice.reset()
        countIn.start(Self.silentCountIn(holdingSongFor: waiting))
    }

    /// While the song waits for the click played on to land
    /// (``ClickPlayedOn/songWaiting(_:handsOverAt:songLead:)``), the wait
    /// at the speed now, which a speed changed since Play moves. The
    /// click silenced, turned off or held, leaves nothing to wait for:
    /// the song comes in at once.
    private func waitForClickPlayedOn(_ control: PlaybackControl) {
        guard countIn.framesToSong > 0, let waiting = playedOn.framesToSong(speed: control.speed)
        else { return }
        guard control.clickVolume > 0 else {
            playedOn.stop()
            countIn.start(nil)
            return
        }
        countIn.start(Self.silentCountIn(holdingSongFor: waiting))
    }

    /// A count-in of no clicks, which holds the song `frames` output
    /// frames while it waits for the click played on.
    private static func silentCountIn(holdingSongFor frames: Int) -> CountIn? {
        frames > 0
            ? CountIn(clicks: 0, firstClick: 0, spacing: 1, beatsPerBar: 1, songStarts: frames)
            : nil
    }

    /// Where the song plays on from as heard, and the source frames of rest
    /// to come first: never the loop's end, which the transport would read
    /// past, but its start, after what is left of the rest between passes.
    private func whereTheSongPlaysOn(_ control: PlaybackControl) -> (frame: Int, rest: Int) {
        let heard = Int(timeline.heard(at: Double(emitted)).frame)
        guard let loop = transport.loop, heard == loop.upperBound else { return (heard, 0) }
        let rested = Int(timeline.framesStanding(at: Double(emitted)) * control.speed)
        return (loop.lowerBound, max(0, transport.restBetweenPasses - rested))
    }

    /// What a seek or loop the transport refused needs: nothing. Playing
    /// carries on as it was, as nothing on the render thread can say so,
    /// and the player only asks for frames inside the song.
    private static func playOn(refusing error: Transport.Failure) {
        switch error {
        case .emptySong, .positionOutsideSong, .loopOutsideSong: break
        }
    }

    /// The loop's passes as heard, counted again as the transport counts
    /// them, once a change of the loop or its times lets the loop that
    /// played its last play on: a take begun before Play answers the pass
    /// the song plays on in. Played out, nothing waits to sound, so the
    /// heard playhead stands where the last pass ended.
    private func countHeardPassesAgain() {
        let standing = timeline.heard(at: Double(emitted))
        guard standing.completedPasses != transport.completedLoopPasses else { return }
        timeline.restart(
            at: Int(standing.frame), passes: transport.completedLoopPasses, output: emitted)
    }

    /// Applies what changed since the last block: a new seek, loop or pitch.
    private func apply(_ control: PlaybackControl) {
        if let seek = control.seek, seek.generation != appliedSeekGeneration {
            appliedSeekGeneration = seek.generation
            do {
                try transport.seek(to: seek.frame)
                timeline.restart(
                    at: seek.frame, passes: transport.completedLoopPasses, output: emitted)
                needsJump = true
                fade.silence()
                click.reset()
                // Play with a jump hands over from the click played on, to
                // the song from where it jumps to (handOverIfPlayingOn), as
                // Play where it stands does; a count-in counts the song in
                // itself, and a jump while paused clicks on from there.
                if seek.countIn != nil || !control.isPlaying || !playedOn.isClicking {
                    playedOn.stop()
                }
                countIn.start(seek.countIn)
                voice.reset()
                halt = transport.isAtEnd ? .endOfSong : nil
            } catch {
                Self.playOn(refusing: error)
            }
        }
        applyPasses(control)
        if control.transpose != stretcher.transpose { stretcher.transpose = control.transpose }
    }

    /// Applies a change of the loop, its times or the rest between them:
    /// one that lets the loop that played its last play on counts its
    /// passes again.
    private func applyPasses(_ control: PlaybackControl) {
        let passesWereDone = halt == .passesDone
        if control.stopAfterPasses != appliedStopAfter {
            appliedStopAfter = control.stopAfterPasses
            transport.stopAfterPasses = control.stopAfterPasses
            if halt == .passesDone { halt = nil }
        }
        transport.restBetweenPasses = control.loopRest
        if control.loop != appliedLoop {
            appliedLoop = control.loop
            if halt == .passesDone { halt = nil }
            if let loop = control.loop {
                do {
                    try transport.setLoop(Self.playable(loop, in: transport.length))
                } catch {
                    Self.playOn(refusing: error)
                }
            } else {
                transport.clearLoop()
            }
        }
        if passesWereDone, halt == nil { countHeardPassesAgain() }
        appliedPassesGeneration = control.passesGeneration
    }
}

extension PracticeRenderer {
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

    /// Why playback stopped by itself, while it stays stopped.
    public enum Halt: Equatable, Sendable {
        /// It ran off the end of the song; a seek starts it again.
        case endOfSong
        /// The loop played the chosen number of times; a new loop, a seek
        /// or a new number of passes starts it again.
        case passesDone
    }

    /// How long the sound takes to fade in or out when it starts, stops or
    /// jumps: short enough to feel immediate, long enough not to click.
    public static let fadeSeconds = 0.005

    /// A range read, where it began in its input, the loop's passes
    /// before it, and whether it ends one.
    fileprivate struct Read {
        var range: Range<Int>
        var offset: Int
        var passes: Int
        var endsPass: Bool
    }
}

/// Where a jump's fade-out is played before it is laid under the jump.
/// Allocated once, for the render thread.
private final class JumpTail {
    private let buffers: [UnsafeMutableBufferPointer<Float>]
    /// The buffers' starts, for the stretcher to write to.
    let pointers: [UnsafeMutablePointer<Float>?]

    init(frames: Int) {
        buffers = (0..<2).map { _ in
            let buffer = UnsafeMutableBufferPointer<Float>.allocate(capacity: frames)
            buffer.initialize(repeating: 0)
            return buffer
        }
        pointers = buffers.map(\.baseAddress)
    }

    deinit {
        buffers.forEach { $0.deallocate() }
    }

    /// The first `frames`, to work on.
    func destination(frames: Int) -> StereoDestination {
        StereoDestination(
            left: UnsafeMutableBufferPointer(rebasing: buffers[0][0..<frames]),
            right: UnsafeMutableBufferPointer(rebasing: buffers[1][0..<frames]))
    }

    /// Adds the first `frames` into `destination`.
    func mix(_ frames: Int, into destination: StereoDestination) {
        for frame in 0..<frames {
            destination.left[frame] += buffers[0][frame]
            destination.right[frame] += buffers[1][frame]
        }
    }
}

/// The output's gain, eased toward full or silence by a step each frame.
/// Counted in whole steps, so it reaches silence exactly.
private struct Fade {
    /// Frames from silence to full.
    let frames: Int
    /// Steps up from silence, 0 through `frames`.
    private var level = 0

    init(frames: Int) {
        self.frames = frames
    }

    /// Whether any sound gets through.
    var isAudible: Bool { level > 0 }
    /// Frames until silence, fading out from here.
    var framesToSilence: Int { level }

    /// Silences it at once.
    mutating func silence() {
        level = 0
    }

    /// Scales the first `count` frames of `destination`, easing toward full
    /// sound when `up`, else toward silence.
    mutating func apply(to destination: StereoDestination, frames count: Int, up: Bool) {
        guard !(up && level == frames) else { return }
        for frame in 0..<count {
            level = up ? min(frames, level + 1) : max(0, level - 1)
            let gain = Float(level) / Float(frames)
            destination.left[frame] *= gain
            destination.right[frame] *= gain
        }
    }
}
