@preconcurrency import AVFoundation
import Audio
import Library
import PracticeVocabulary
import Synchronization

/// Plays a song's four stems live through `AVAudioEngine`.
///
/// The main actor changes the controls; the audio thread renders with
/// ``PracticeRenderer``. They share only a `Mutex`-guarded
/// ``PlaybackControl``, which the audio thread takes with a try-lock (it never
/// waits; a busy lock means it reuses the last control), and what the
/// audio thread publishes after each block, the same way: where the song is
/// heard, and whether it stopped.
@MainActor
public final class PracticePlayer {
    /// Where the audio goes.
    public enum Output: Sendable {
        /// The Mac's speakers or headphones.
        case speakers
        /// Nowhere until ``renderOffline(frames:)`` asks: for tests.
        case offline
    }

    private let engine: AVAudioEngine
    private let shared: RenderShared
    private var control = PlaybackControl() {
        didSet { shared.control.withLock { $0 = control } }
    }
    private var seekGeneration = 0
    /// Every take list handed over that the audio thread may still hold.
    private var keptTakes: [HandedTakes] = []
    private var takesGeneration = 0
    private let output: Output
    private lazy var recorder = TakeRecorder(engine: engine)
    /// Offline (in tests), the song frame the take being recorded starts
    /// at: where the song stood as it began, or where a seek asked since
    /// moves it, as Play's own jump does. On a device the first block the
    /// song is heard in places it; offline no block carries the time.
    private var offlineTakeStart: Int?
    /// The pitch the take being recorded began at, which it keeps.
    private var takePitch = PlayedPitch.asRecorded
    /// When a take recorded now began: only a block played after it places
    /// the take.
    private var takeSince = PublishedAnchor.Moment(seek: 0, hostSeconds: 0)
    /// Samples per second of the song.
    public let sampleRate: Double
    /// The song's length in frames.
    private let length: Int

    /// Stops the audio before anything the audio thread reads goes: the
    /// take lists kept for it go with the player, and the recorder holds the
    /// engine too, so without this the engine could run on past them.
    isolated deinit {
        engine.stop()
    }

    /// Why the song can't be heard.
    public enum Failure: Error, Equatable {
        /// The song can't reach the output: the engine refused it, or
        /// couldn't start, as with no sound device.
        case noOutput
    }

    /// A player for the four stems, which must match in length and rate.
    /// Throws ``PracticeRenderer/Failure/stemsDoNotMatch`` when they
    /// don't, and ``Failure/noOutput`` when the engine refuses the song or
    /// can't start.
    public convenience init(stems: [Stem: AudioSamples], output: Output = .speakers) throws {
        try self.init(stems: stems, engine: AVAudioEngine(), output: output)
    }

    /// A player for the four stems on `engine`, rendering offline: for
    /// tests, which can stop the engine as a change of sound device does.
    package convenience init(stems: [Stem: AudioSamples], engine: AVAudioEngine) throws {
        try self.init(stems: stems, engine: engine, output: .offline)
    }

    private init(stems: [Stem: AudioSamples], engine: AVAudioEngine, output: Output) throws {
        self.engine = engine
        self.output = output
        let renderer = try PracticeRenderer(stems: stems)
        sampleRate = renderer.sampleRate
        length = renderer.length
        shared = RenderShared(renderer: renderer)
        guard
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)
        else { throw PracticeRenderer.Failure.stemsDoNotMatch }
        let source = AVAudioSourceNode(format: format, renderBlock: shared.renderBlock())
        engine.attach(source)
        do {
            try engine.connectNode(source, to: engine.mainMixerNode, format: format)
            if output == .offline {
                try engine.enableManualRenderingMode(
                    .offline, format: format,
                    maximumFrameCount: AVAudioFrameCount(PracticeRenderer.maximumBlockFrames))
            }
            try engine.start()
        } catch {
            throw Failure.noOutput
        }
        noteOutputLatency()
    }

    /// Tells the audio thread how long the output takes to reach the
    /// listener, for the position: the device's latency changes with the
    /// device, so it is read again each time playback starts.
    private func noteOutputLatency() {
        let frames = Int((engine.outputNode.presentationLatency * sampleRate).rounded())
        shared.outputLatency.store(frames, ordering: .relaxed)
    }

    /// The frame the listener hears now, not the one the stretcher is
    /// reading ahead of it, through the speakers' delay too, and moved on
    /// since the latest block (on speakers): a playhead drawn from it each
    /// display frame moves smoothly. A seek's frame from the moment it is
    /// asked for, though the audio thread takes it up a block later.
    public var position: Int {
        if let seek = pendingSeek { return seek.frame }
        let stamp = shared.playhead.withLock { $0 }
        return min(Int(stamp.frame(atHost: RenderShared.hostNow())), length)
    }

    /// How many times the loop has played through, as heard.
    public var completedLoopPasses: Int {
        shared.playhead.withLock { $0.playhead.completedPasses }
    }

    /// Why playback stopped by itself, while it stays stopped: the song
    /// ran off its end, or the loop played ``stopAfterPasses`` times; nil
    /// while it can play. A seek plays on again, and a new loop or number
    /// of times lets the loop play on, so one the audio thread hasn't
    /// taken up yet already clears what it will.
    public var halt: PracticeRenderer.Halt? {
        let takenUp = shared.takenUp.load(ordering: .acquiring)
        guard !takenUp.awaitsSeek(of: control) else { return nil }
        // After the acquiring load that says what is taken up: the audio
        // thread stores the halt before it releases that.
        let halt = shared.halt.load(ordering: .relaxed).halt
        guard halt == .passesDone, takenUp.awaitsPasses(of: control) else { return halt }
        return nil
    }

    /// Whether the song is being counted in, playing: the latest seek
    /// counted in, and none of the song is heard since. Through the count-in
    /// the heard playhead stands where the song starts, still. Never while
    /// the engine is stopped: a change of sound device stops it, and
    /// nothing here starts it again, so a seek is never taken up and the
    /// playhead never moves, and what they say goes stale for good.
    public var isCountingIn: Bool {
        guard engine.isRunning, control.isPlaying, let seek = control.seek, seek.countIn != nil
        else {
            return false
        }
        guard pendingSeek == nil else { return true }
        let heard = shared.playhead.withLock { $0.playhead }
        return heard.rate == 0 && Int(heard.frame) == seek.frame
    }

    /// The beat of its bar, from 0, the count-in of Play is heard on, as
    /// the latest block left it, for the beat lights: until the song is
    /// heard; nil with none under way.
    public var countInBeatHeard: Int? {
        shared.countInBeatHeard.load(ordering: .relaxed).beat
    }

    /// Whether the click played on is still heard, as the latest block
    /// left it: while it clicks over the paused song, and after Play,
    /// through the song's wait and over its opening, until the song's own
    /// click takes over from it.
    public var isClickPlayedOnHeard: Bool {
        shared.clickPlayedOnHeard.load(ordering: .relaxed)
    }

    /// The seek asked for that the audio thread hasn't taken up yet, if any.
    private var pendingSeek: SeekRequest? {
        guard let seek = control.seek,
            shared.takenUp.load(ordering: .acquiring).awaitsSeek(of: control)
        else { return nil }
        return seek
    }

    /// Stop after the loop plays this many times; nil loops forever.
    public var stopAfterPasses: Int? {
        get { control.stopAfterPasses }
        set { control.stopAfterPasses = newValue }
    }

    /// The slowest and fastest the player plays.
    public static let speedRange = PracticeRenderer.speedRange

    /// 1 is as recorded; 0.5 is half speed. Pitch does not change. Kept
    /// within ``speedRange``, whatever is asked.
    public var speed: Double {
        get { control.speed }
        set { control.speed = PracticeRenderer.playable(newValue) }
    }

    /// The pitch the song plays at: its Key, and the tuning correction on
    /// top. A take recorded keeps the one it began at.
    public var pitch = PlayedPitch.asRecorded {
        didSet { control.transpose = Semitones(pitch.semitones) }
    }

    /// The stems' fader strips.
    public var mix: MixSettings {
        get { control.mix }
        set { control.mix = newValue }
    }

    /// The fewest frames a loop plays; a shorter one is lengthened.
    public static let shortestLoop = PracticeRenderer.shortestLoop

    /// The looped range in frames, if any; at least ``shortestLoop`` long
    /// (``playable(_:)``).
    public var loop: Range<Int>? {
        get { control.loop }
        set { control.loop = newValue.map(playable) }
    }

    /// Frames of rest after each pass of the loop.
    public var loopRest: Int {
        get { control.loopRest }
        set { control.loopRest = newValue }
    }

    /// The register to hear on its own, or nil for the whole song.
    public var focus: FocusBand? {
        get { control.focus }
        set { control.focus = newValue }
    }

    /// Hands the song's beats, found `seconds` into it, to the audio
    /// thread for its click, which goes on past the last found at the
    /// tempo of the last few (``BeatList``). Returns the list the click
    /// plays, for the beat lights. Kept for the player's life and never
    /// replaced, so the audio thread only takes a reference and never
    /// frees anything: the first handed over stays.
    public func useBeats(atSeconds seconds: [Double]) -> BeatList {
        let beats = BeatList(frames: seconds.map { Int(($0 * sampleRate).rounded()) })
        return shared.beats.withLock { handed in
            if let handed { return handed }
            handed = beats
            return beats
        }
    }

    /// The song's click: 0 is off.
    public var clickVolume: Float {
        get { control.clickVolume }
        set { control.clickVolume = newValue }
    }

    /// Beats in a bar, for the click's accent.
    public var beatsPerBar: Int {
        get { control.beatsPerBar }
        set { control.beatsPerBar = newValue }
    }

    /// How many clicks after the first played the click's accent falls,
    /// wrapping at ``beatsPerBar``.
    public var accentOffset: Int {
        get { control.accentOffset }
        set { control.accentOffset = newValue }
    }

    /// Which of the song's beats the click plays.
    public var clickGrid: ClickGrid {
        get { control.clickGrid }
        set { control.clickGrid = newValue }
    }

    /// Hands the takes to play along to the audio thread. A list handed
    /// over is kept until the audio thread has taken a later one, so it
    /// never frees one when it moves to the next; lists it has moved past
    /// are let go here.
    public func use(_ takes: TakeList) {
        let taken = shared.takenGeneration.load(ordering: .acquiring)
        keptTakes.removeAll { $0.generation < taken }
        takesGeneration += 1
        let handed = HandedTakes(list: takes, generation: takesGeneration)
        keptTakes.append(handed)
        shared.takes.withLock { $0 = handed }
    }

    /// The whole song's volume, under the person's own playing: 0 is
    /// silent, 1 as mixed.
    public var volume: Float {
        get { engine.mainMixerNode.outputVolume }
        set { engine.mainMixerNode.outputVolume = newValue }
    }

    /// How loud the takes play: 0 is off.
    public var takeVolume: Float {
        get { control.takeVolume }
        set { control.takeVolume = newValue }
    }

    /// Whether the song's click plays on while it is paused, from where
    /// it stands (``PlaybackControl/isClickPlayedOn``); Play hands it to the
    /// song's own.
    public var isClickPlayedOn: Bool {
        get { control.isClickPlayedOn }
        set { control.isClickPlayedOn = newValue }
    }

    /// Starts playing; a click played on while paused hands over to the
    /// song's own in the same change, so the audio thread never sees it
    /// stop before the song plays.
    public func play() {
        noteOutputLatency()
        var playing = control
        playing.isPlaying = true
        playing.isClickPlayedOn = false
        control = playing
    }

    /// Pauses, keeping the position.
    public func pause() {
        control.isPlaying = false
    }

    /// Jumps to `seconds` into the song.
    public func seek(toSeconds seconds: Double) {
        seek(toFrame: Int(seconds * sampleRate))
    }

    /// Plays from `seconds` into the song, after `countIn`'s clicks if
    /// given, as ``play(fromFrame:countingIn:)`` does.
    public func play(fromSeconds seconds: Double, countingIn countIn: CountIn? = nil) {
        play(fromFrame: Int(seconds * sampleRate), countingIn: countIn)
    }

    private func seek(toFrame frame: Int) {
        control.seek = nextSeek(toFrame: frame, countingIn: nil)
    }

    /// A seek to `frame` newer than any asked for before.
    private func nextSeek(toFrame frame: Int, countingIn countIn: CountIn?) -> SeekRequest {
        seekGeneration += 1
        if offlineTakeStart != nil { offlineTakeStart = frame }
        return SeekRequest(frame: frame, generation: seekGeneration, countIn: countIn)
    }

    /// Renders `frames` frames in offline mode and returns them.
    public func renderOffline(frames: Int) throws -> AudioSamples {
        let format = engine.manualRenderingFormat
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
            let data = buffer.floatChannelData
        else { throw PracticeRenderer.Failure.stemsDoNotMatch }
        var channels = [[Float]](repeating: [], count: Int(format.channelCount))
        var remaining = frames
        while remaining > 0 {
            let block = AVAudioFrameCount(min(remaining, PracticeRenderer.maximumBlockFrames))
            _ = try engine.renderOffline(block, to: buffer)
            for index in channels.indices {
                channels[index] += UnsafeBufferPointer(
                    start: data[index], count: Int(buffer.frameLength))
            }
            remaining -= Int(buffer.frameLength)
        }
        return AudioSamples(channels: channels, sampleRate: format.sampleRate)
    }
}

/// Recording a take along with the song.
extension PracticePlayer {
    /// Which song frame was heard when, from the latest block played since
    /// the take began.
    private var anchor: TakeAnchor? {
        shared.anchor.withLock { $0 }.flatMap { $0.places(since: takeSince) }
    }

    /// Why recording could not start.
    public enum RecordingFailure: Error {
        /// No input to record from.
        case noInput
    }

    /// Whether a take is being recorded.
    public var isRecording: Bool {
        output == .offline ? offlineTakeStart != nil : recorder.isRecording
    }

    /// Starts recording input `channel` along with the song. Offline (in
    /// tests) it records silence, as there is no input.
    public func startRecording(channel: InputChannel) throws(RecordingFailure) {
        takeSince = PublishedAnchor.Moment(
            seek: seekGeneration, hostSeconds: RenderShared.hostNow())
        takePitch = pitch
        guard output == .speakers else {
            offlineTakeStart = position
            return
        }
        do { try recorder.start(channel: channel, countedIn: takeCountIn) } catch { throw .noInput }
    }

    /// Moves what was recorded so far off the input thread; call it often
    /// (each display frame) while recording.
    public func drainRecording() {
        if output == .speakers { recorder.drain(anchor: anchor) }
    }

    /// Stops recording at once and returns what was recorded, placed against
    /// the song, or nil when nothing was recorded while the song played. Its
    /// ``Recording/take()`` brings the sound to the song's rate, which is
    /// for off the main actor.
    public func stopRecording() -> Recording? {
        stopRecording(endingAt: nil)
    }

    /// Stops recording at once, as ``stopRecording()`` does, the take
    /// ending at the loop's end, where the pass it answers ended: what was
    /// recorded since came round the loop again, and would play against
    /// the wrong place.
    public func stopRecordingAtTheLoopsEnd() -> Recording? {
        stopRecording(endingAt: control.loop?.upperBound)
    }

    /// Stops recording at once, the take ending at song frame `end`, or
    /// where the song is.
    private func stopRecording(endingAt end: Int?) -> Recording? {
        guard output == .speakers else {
            // Recorded from where the song plays since the take began,
            // where a count-in brings the song in: no count-in to leave out.
            defer { offlineTakeStart = nil }
            let stop = end ?? position
            guard let start = offlineTakeStart, stop > start else { return nil }
            let frames = Int(Double(stop - start) / speed)
            return Recording(
                samples: [Float](repeating: 0, count: frames), sampleRate: sampleRate,
                songRate: sampleRate, sourceStart: start, speed: speed, pitch: takePitch)
        }
        let recording = recorder.stop(
            anchor: anchor, inputLatency: engine.inputNode.presentationLatency,
            outputLatency: engine.outputNode.presentationLatency, songRate: sampleRate,
            pitch: takePitch)
        guard let end else { return recording }
        return recording?.ending(at: end)
    }
}

extension PracticePlayer {
    /// Where a take begun now answers the song, in the count-in under way:
    /// the song comes in at its seek, and the take is kept from its last
    /// beat, where a pickup is played, never after the song came in nor
    /// over the end of a take played along (``CountedIn``).
    /// ``CountedIn/none`` with none.
    private var takeCountIn: CountedIn {
        guard isCountingIn, let seek = control.seek, let countIn = seek.countIn else {
            return .none
        }
        return CountedIn(
            countIn, to: seek.frame, atSpeed: speed, transpose: control.transpose,
            alongWith: keptTakes.last?.list ?? TakeList([]))
    }

    /// `loop` as ``loop`` holds it once handed over: at least
    /// ``shortestLoop`` frames, ending no later than the song. Known
    /// before it is handed over, so a take can end first.
    public func playable(_ loop: Range<Int>) -> Range<Int> {
        PracticeRenderer.playable(loop, in: length)
    }

    /// Plays from song frame `frame`, after `countIn`'s clicks if given,
    /// which play in the song's own callback, timed to the frame. A take
    /// recorded from the first click is placed against the song all the
    /// same. The jump and Play are one change of the controls, so the
    /// audio thread never takes the jump paused, nor a count-in without
    /// Play. Counting in again to a frame ``frameCountedInTo(onceTheLoopIs:)``
    /// gave lands on it exactly, where one through seconds may land a
    /// frame early.
    public func play(fromFrame frame: Int, countingIn countIn: CountIn? = nil) {
        noteOutputLatency()
        var playing = control
        playing.seek = nextSeek(toFrame: frame, countingIn: countIn)
        playing.isPlaying = true
        playing.isClickPlayedOn = false
        control = playing
    }

    /// The song frame the count-in under way counts in to again once the
    /// loop is `loop`: the new loop's start where it counted in to the
    /// old one's, as a run over the loop does, so an edge moved in the
    /// count-in is heard in the first pass; else where the song stands.
    /// Nil with no count-in under way.
    public func frameCountedInTo(onceTheLoopIs loop: Range<Int>?) -> Int? {
        guard isCountingIn, let seek = control.seek else { return nil }
        guard let loop, seek.frame == self.loop?.lowerBound else { return seek.frame }
        return loop.lowerBound
    }
}

/// Which song frame was heard when, as the audio thread published it, and
/// when it did: a take is placed only by a block played after it began.
private struct PublishedAnchor: Sendable {
    /// A moment in the player's life: the latest seek asked for, or played
    /// after, and the host clock in seconds.
    struct Moment: Sendable {
        let seek: Int
        let hostSeconds: Double
    }

    let anchor: TakeAnchor
    let at: Moment

    /// The anchor, if it was played after `moment`: a block from before a
    /// pause, or from before the jump a take counted in begins with, would
    /// place the take where the song no longer is.
    func places(since moment: Moment) -> TakeAnchor? {
        at.seek >= moment.seek && at.hostSeconds >= moment.hostSeconds ? anchor : nil
    }
}

/// A take list as handed to the audio thread, numbered in the order handed.
private struct HandedTakes: Sendable {
    let list: TakeList
    let generation: Int
}

/// ``PracticeRenderer/Halt`` as the audio thread publishes it after each
/// block: one value in one atomic, so a reader never sees the song's end
/// and the loop's last time at once.
private enum PublishedHalt: UInt8, AtomicRepresentable {
    case playable, endOfSong, passesDone

    init(_ halt: PracticeRenderer.Halt?) {
        switch halt {
        case nil: self = .playable
        case .endOfSong: self = .endOfSong
        case .passesDone: self = .passesDone
        }
    }

    var halt: PracticeRenderer.Halt? {
        switch self {
        case .playable: nil
        case .endOfSong: .endOfSong
        case .passesDone: .passesDone
        }
    }
}

/// A count-in's beat heard, or none, as one word the audio thread
/// stores without a lock.
private struct PublishedCountInBeat: AtomicRepresentable {
    typealias AtomicRepresentation = Int.AtomicRepresentation

    /// The beat, from 0.
    let beat: Int?

    init(_ beat: Int?) {
        self.beat = beat
    }

    static func encodeAtomicRepresentation(
        _ value: consuming PublishedCountInBeat
    ) -> AtomicRepresentation {
        Int.encodeAtomicRepresentation(value.beat ?? -1)
    }

    static func decodeAtomicRepresentation(
        _ representation: consuming AtomicRepresentation
    ) -> PublishedCountInBeat {
        let beat = Int.decodeAtomicRepresentation(representation)
        return PublishedCountInBeat(beat >= 0 ? beat : nil)
    }
}

/// The latest seek and loop generations the audio thread has taken up:
/// one value, released by one store, so a reader that sees either taken up
/// reads what that block published with it.
private struct TakenUp: AtomicRepresentable {
    typealias AtomicRepresentation = WordPair.AtomicRepresentation

    /// The ``SeekRequest/generation`` of the latest seek.
    let seek: Int
    /// The ``PlaybackControl/passesGeneration`` of the latest loop and
    /// stop-after.
    let passes: Int

    /// Whether `control`'s seek is still to be taken up.
    func awaitsSeek(of control: PlaybackControl) -> Bool {
        control.seek.map { seek < $0.generation } ?? false
    }

    /// Whether a change of `control`'s loop or stop-after is still to be
    /// taken up.
    func awaitsPasses(of control: PlaybackControl) -> Bool {
        passes < control.passesGeneration
    }

    static func encodeAtomicRepresentation(_ value: consuming TakenUp) -> AtomicRepresentation {
        WordPair.encodeAtomicRepresentation(
            WordPair(first: UInt(bitPattern: value.seek), second: UInt(bitPattern: value.passes)))
    }

    static func decodeAtomicRepresentation(
        _ representation: consuming AtomicRepresentation
    ) -> TakenUp {
        let pair = WordPair.decodeAtomicRepresentation(representation)
        return TakenUp(seek: Int(bitPattern: pair.first), passes: Int(bitPattern: pair.second))
    }
}

/// What the main actor and the audio thread share. Everything here is either
/// synchronized (`control`, `beats`, `takes`, `anchor`, `playhead`,
/// `clickPlayedOnHeard`, `countInBeatHeard`, `outputLatency`, `takenUp`,
/// `takenGeneration`, `halt`) or touched
/// only by the audio thread after initialization
/// (`renderer`, `lastControl`, `usedTakes`), which is why the
/// `@unchecked Sendable` is sound.
private final class RenderShared: @unchecked Sendable {
    let control = Mutex(PlaybackControl())
    /// Set once from the main actor; read by reference on the audio thread.
    let beats = Mutex<BeatList?>(nil)
    /// The latest takes; the main actor keeps each list alive until the
    /// audio thread has taken a later one.
    let takes = Mutex<HandedTakes?>(nil)
    /// The generation of the takes the audio thread plays from, published
    /// once it has let go of every earlier list.
    let takenGeneration = Atomic<Int>(0)
    /// Which song frame was heard when, from the latest block.
    let anchor = Mutex<PublishedAnchor?>(nil)
    private var usedTakes: TakeList?
    /// Where the song is heard, from the latest block.
    let playhead: Mutex<PlayheadStamp>
    /// Whether the click played on is heard, from the latest block.
    let clickPlayedOnHeard = Atomic<Bool>(false)
    /// The count-in's beat heard, from the latest block.
    let countInBeatHeard = Atomic(PublishedCountInBeat(nil))
    /// Frames the output takes to reach the listener.
    let outputLatency = Atomic<Int>(0)
    /// The latest seek and loop generations the renderer has taken up.
    let takenUp = Atomic(TakenUp(seek: 0, passes: 0))
    /// Why playback stopped by itself, from the latest block.
    let halt = Atomic<PublishedHalt>(.playable)
    private let renderer: PracticeRenderer
    private var lastControl = PlaybackControl()

    init(renderer: PracticeRenderer) {
        self.renderer = renderer
        playhead = Mutex(
            PlayheadStamp(
                playhead: renderer.playhead(), hostSeconds: nil,
                sampleRate: renderer.sampleRate))
    }

    /// The host clock now, in seconds: the clock block timestamps use.
    static func hostNow() -> Double {
        AVAudioTime.seconds(forHostTime: mach_absolute_time())
    }

    /// Publishes what the listener hears as this block is rendered, the
    /// song, the click played on and a count-in: the renderer's output reaches them
    /// after the rest of the time until the block plays and the output's
    /// latency, when the block's time is known. Offline, what is rendered
    /// counts as heard. Returns whether the playhead was published: the
    /// main actor may hold the lock, and never waits long.
    private func publishPlayhead(at time: AudioTimeStamp, frames: Int) -> Bool {
        let stamp: PlayheadStamp
        let behind: Int
        if time.mFlags.contains(.hostTimeValid) {
            let now = Self.hostNow()
            let untilPlayed = AVAudioTime.seconds(forHostTime: time.mHostTime) - now
            behind = max(
                0,
                frames + Int((untilPlayed * renderer.sampleRate).rounded())
                    + outputLatency.load(ordering: .relaxed))
            stamp = PlayheadStamp(
                playhead: renderer.playhead(framesBehind: behind), hostSeconds: now,
                sampleRate: renderer.sampleRate)
        } else {
            behind = 0
            stamp = PlayheadStamp(
                playhead: renderer.playhead(), hostSeconds: nil, sampleRate: renderer.sampleRate)
        }
        clickPlayedOnHeard.store(
            renderer.isClickPlayedOnHeard(framesBehind: behind), ordering: .relaxed)
        countInBeatHeard.store(
            PublishedCountInBeat(renderer.countInBeatHeard(framesBehind: behind)),
            ordering: .relaxed)
        return playhead.withLockIfAvailable { $0 = stamp } != nil
    }

    /// Publishes which song frame this block puts out when, if the block's
    /// time is known (it is not when rendering offline).
    private func publishAnchor(at time: AudioTimeStamp) {
        guard let heard = renderer.heard, time.mFlags.contains(.hostTimeValid) else { return }
        let start = AVAudioTime.seconds(forHostTime: time.mHostTime)
        let anchor = TakeAnchor(
            hostSeconds: start + Double(heard.outputFrame) / renderer.sampleRate,
            source: Double(heard.source), speed: lastControl.speed,
            sampleRate: renderer.sampleRate)
        let published = PublishedAnchor(
            anchor: anchor,
            at: PublishedAnchor.Moment(
                seek: renderer.appliedSeekGeneration, hostSeconds: Self.hostNow()))
        _ = self.anchor.withLockIfAvailable { $0 = published }
    }

    nonisolated func renderBlock() -> AVAudioSourceNodeRenderBlock {
        { [self] _, timestamp, frameCount, bufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard buffers.count >= 2,
                let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                let right = buffers[1].mData?.assumingMemoryBound(to: Float.self)
            else { return kAudioUnitErr_InvalidParameter }
            if let latest = control.withLockIfAvailable({ $0 }) { lastControl = latest }
            if !renderer.hasBeats, let list = beats.withLockIfAvailable({ $0 }).flatMap({ $0 }) {
                renderer.use(list)
            }
            if let handed = takes.withLockIfAvailable({ $0 }).flatMap({ $0 }),
                handed.list !== usedTakes
            {
                usedTakes = handed.list
                renderer.use(handed.list)
                takenGeneration.store(handed.generation, ordering: .releasing)
            }
            let frames = Int(frameCount)
            renderer.render(
                lastControl,
                into: StereoDestination(
                    left: UnsafeMutableBufferPointer(start: left, count: frames),
                    right: UnsafeMutableBufferPointer(start: right, count: frames)))
            // Before the seek and loop are said taken up, which releases
            // it: a reader that sees neither pending reads this block's halt,
            // never the one before them, which would pause it right after
            // Play, or hold it after a new loop.
            halt.store(PublishedHalt(renderer.halt), ordering: .relaxed)
            // A seek counts as taken up once a playhead after it is out, so
            // the position never shows one from before it.
            if publishPlayhead(at: timestamp.pointee, frames: frames) {
                takenUp.store(
                    TakenUp(
                        seek: renderer.appliedSeekGeneration,
                        passes: renderer.appliedPassesGeneration),
                    ordering: .releasing)
            }
            publishAnchor(at: timestamp.pointee)
            return noErr
        }
    }
}
