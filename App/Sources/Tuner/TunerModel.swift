import AudioEngine
import Foundation
import Journal
import Observation
import Synchronization
import Theory
import Tuner

/// The tuner: listens to the guitar, shows the latest reading, and plays
/// reference strings. One for the app, shared by its windows.
@MainActor
@Observable
final class TunerModel {
    /// What the screens showing the tuner hear through their one input,
    /// and how many there are.
    var listening: TunerListening { input.listening }

    /// The latest reading while listening.
    var reading: TunerReading? { listening.reading }

    var isListening: Bool { listening.isListening }

    /// Why the tuner cannot listen, if it cannot.
    var problem: InputProblem? { listening.failure.map(InputProblem.init) }
    /// The pitch of A4, the person practicing's, read as the tuner uses
    /// it: 440 Hz unless they change it in Settings › Advanced.
    var pitchOfA: PitchOfA { readPitchOfA() }
    @ObservationIgnored private let readPitchOfA: @MainActor () -> PitchOfA
    /// The tuning, and the string measured from.
    private(set) var target = TuningTarget()
    /// The tuning to tune to; a song's own when its player asks. Another
    /// tuning finds the string played again.
    var tuning: GuitarTuning {
        get { target.tuning }
        set { target.choose(newValue) }
    }
    /// The tuner the app opens on, in this run of the app: the last string
    /// it heard, and when the guitar was in tune there. Never saved: the
    /// next launch opens on the tuner again. Not observed: it hears every
    /// reading, many a second, and every window reads when it was tuned.
    @ObservationIgnored private var launch = LaunchTuning()
    /// When the guitar was in tune at the tuner the app opened on, for
    /// the person who tuned it: every window's plan for them made within
    /// the hour after leaves Tune out. Nil for anyone else, as people may
    /// not share a guitar.
    private(set) var launchTunedAt: Date?
    /// Who practiced as the guitar was tuned at launch, and who practices.
    @ObservationIgnored private var tunedBy: UUID?
    @ObservationIgnored private var practicing: UUID?
    /// The input the screens share.
    private let input: TunerInput
    private let tone: ReferenceTone
    private let hearsItsReference: HearsItsReference
    /// The reference last plucked, as the input hears it.
    @ObservationIgnored private var reference = OwnReference.notPlucked
    /// The reference still ringing, while what the input hears may be it,
    /// through the Mac's microphone from speakers: no reading shows, and
    /// the screen says it listens again once the reference ends, naming
    /// it by its string while that is the one chosen.
    private(set) var waitsOutItsReference: OwnReference.Ringing?
    private var quietBlocks = 0

    /// How the input hears the reference plucked for a string, sounding
    /// until the time given, if it sounds.
    typealias HearsItsReference =
        @MainActor (GuitarString, ContinuousClock.Instant?) -> OwnReference

    /// A tuner hearing `source`, tuning to the A `pitchOfA` reads as it
    /// tunes, once `mayListen` says so, by default once
    /// the person allows the microphone, asked the first time; the screens
    /// hearing it as `listening` says, closed but in a preview. Its
    /// reference is heard as `hearsItsReference` says, by default as the
    /// Mac's sound path is.
    init(
        source: any SampleSource, pitchOfA: @escaping @MainActor () -> PitchOfA,
        silentReference: Bool = false,
        hearsItsReference: @escaping HearsItsReference = TunerModel.throughTheSoundPath,
        mayListen: @escaping @MainActor () async -> Bool = InputProblem.microphoneAllowed,
        listening: TunerListening = .closed(lastFailure: nil)
    ) {
        input = TunerInput(source: source, mayListen: mayListen, listening: listening)
        readPitchOfA = pitchOfA
        tone = ReferenceTone(silent: silentReference)
        self.hearsItsReference = hearsItsReference
    }

    /// `string`'s reference, sounding until `end`, heard by the input
    /// only from speakers into the Mac's own microphone.
    static func throughTheSoundPath(
        _ string: GuitarString, soundingUntil end: ContinuousClock.Instant?
    ) -> OwnReference {
        OwnReference(
            of: string, soundingUntil: end, inputHearsTheOutput: SoundPath.inputHearsTheOutput)
    }

    /// A screen showing the tuner opened: the first starts listening,
    /// asking for the microphone the first time, and so does one opening
    /// after listening couldn't start.
    func open() {
        guard input.open() == .startsTheInput else { return }
        // Not the screen's own task: the microphone's prompt can outlast
        // the screen that asked, and the start asks after it whether a
        // screen is still open to hear.
        Task { await start() }
    }

    /// Starts listening, once the microphone is allowed, its pitch found
    /// off the main actor.
    private func start() async {
        let detector = Detector()
        do {
            try await input.start { [weak self] samples, rate in
                // Stamped as heard, not as the main actor gets to it: a
                // block heard while the reference rang stays masked.
                let heardAt = ContinuousClock.now
                let pitch = detector.add(samples, rate: rate)
                Task { @MainActor [weak self] in self?.show(pitch, heardAt: heardAt) }
            }
        } catch {
            Mistake.report("The tuner's start, still going on, was refused its answer: \(error)")
        }
    }

    /// Settings chose another input: listening, the tuner hears it at
    /// once.
    func inputChannelChanged() {
        input.inputChannelChanged()
    }

    /// A screen showing the tuner closed: listening stops with the last,
    /// so the Tuner window keeps hearing as a Tune step ends. With the
    /// last, it waits out nothing: no block comes to end the waiting, and
    /// one reopening later would say it until its first block.
    func close() {
        do {
            try input.close()
        } catch {
            Mistake.report("A tuner screen closed with none open: \(error)")
        }
        if case .closed = listening, waitsOutItsReference != nil { waitsOutItsReference = nil }
    }

    /// The person clicked `string`: its note plays, and it alone is
    /// measured from until Auto or another tuning.
    func pick(_ string: GuitarString) {
        target.choose(.string(string))
        tone.pluck(string.midi, at: pitchOfA)
        reference = hearsItsReference(string, tone.soundsUntil)
        waitsOutItsReference = reference.waitedOut(at: .now, measuringFrom: target.choice)
        if waitsOutItsReference != nil { clearReading() }
    }

    /// Clears the reading at once, the last string's note with it: what
    /// follows may be the reference.
    private func clearReading() {
        quietBlocks = 0
        do {
            try input.heard(nil)
        } catch {
            // Not listening: no reading shows to clear.
        }
    }

    /// Finds the string played again.
    func chooseAuto() {
        target.choose(.auto)
    }

    /// The person pressed "I'm in Tune" at the tuner the app opened on.
    func tunedAtLaunch() {
        launch.sayTuned(at: .now)
        tunedBy = practicing
        launchTunedAt = launch.tunedAt
    }

    /// The person left the tuner the app opened on for another screen:
    /// the guitar is in tune if the last string heard was.
    func leftLaunchTuner() {
        launch.leave(at: .now)
        tunedBy = practicing
        launchTunedAt = launch.tunedAt
    }

    /// Shows the pitch the input heard at `heardAt`, `hertz`, or that it
    /// heard none: none, too, while what it heard may be the tuner's own
    /// reference.
    private func show(_ hertz: Double?, heardAt: ContinuousClock.Instant) {
        let waits = reference.waitedOut(at: heardAt, measuringFrom: target.choice)
        if waits != waitsOutItsReference { waitsOutItsReference = waits }
        let reading = reference.guitar(
            in: hertz.map { target.reading(hertz: $0, pitchOfA: pitchOfA) }, at: heardAt)
        quietBlocks = reading == nil ? quietBlocks + 1 : 0
        // Keep the last note on screen through a short gap; clear it after
        // about a second of silence.
        guard reading != nil || quietBlocks > 20 else { return }
        do {
            try input.heard(reading)
        } catch {
            // Sent before the input stopped, and come after: no screen
            // hears it.
            return
        }
        if let reading { launch.hear(reading) }
    }
}

extension TunerModel {
    /// A tuner for previews in `tuning`, its reference strings silent, that
    /// hears `signal`, measuring from the string numbered `chosenString`
    /// or, with none, the nearest; `allowed` false is a person who hasn't
    /// allowed the microphone; `pitch` is A's. A
    /// string's reading shows from the first frame, already listening, so
    /// its input is never started: heard, the reading would arrive a few
    /// blocks after listening starts, after Xcode has taken its picture.
    /// `waitingOutItsReference` is the chosen string's reference just
    /// plucked, heard through the Mac's microphone: listening, as by a
    /// screen open before, no reading shown.
    static func preview(
        _ signal: SynthesizedInput.Signal, tuning: GuitarTuning = .standard,
        chosenString: Int? = nil, allowed: Bool = true, pitch: PitchOfA = .standard,
        waitingOutItsReference: Bool = false
    ) -> TunerModel {
        var target = TuningTarget()
        target.choose(tuning)
        let string = tuning.strings.first { $0.number == chosenString }
        if let string { target.choose(.string(string)) }
        var listening = TunerListening.closed(lastFailure: nil)
        if allowed, case .string(let hertz) = signal {
            // Heard already, as by a screen open before: the preview's own
            // screen opening starts nothing.
            listening = .listening(
                screens: 1, reading: target.reading(hertz: hertz, pitchOfA: pitch))
        }
        if allowed, waitingOutItsReference { listening = .listening(screens: 1, reading: nil) }
        let model = TunerModel(
            source: SynthesizedInput(signal), pitchOfA: { pitch }, silentReference: true,
            mayListen: { allowed }, listening: listening)
        model.target = target
        if waitingOutItsReference, let string {
            model.reference = OwnReference(
                of: string, soundingUntil: .now + .seconds(4), inputHearsTheOutput: true)
            model.waitsOutItsReference = .string(string)
        }
        return model
    }
}

extension InputProblem {
    /// The problem a tuner's start that failed for `failure` says.
    init(_ failure: TunerListening.Failure) {
        switch failure {
        case .microphoneNotAllowed: self = .microphoneNotAllowed
        case .noInput: self = .noInput
        }
    }
}

/// Collects the latest samples on the input's thread and detects their
/// pitch there, so the main actor only receives the answer.
private final class Detector: Sendable {
    private let window = Mutex<[Float]>([])
    private static let size = 4_096

    func add(_ samples: [Float], rate: Double) -> Double? {
        let latest = window.withLock { window in
            window.append(contentsOf: samples)
            if window.count > Self.size { window.removeFirst(window.count - Self.size) }
            return window
        }
        guard latest.count == Self.size else { return nil }
        return PitchDetector.pitch(of: latest, sampleRate: rate).flatMap {
            $0.clarity > 0.85 ? $0.hertz : nil
        }
    }
}

/// The guitar tuned at launch is the person's who tuned it.
extension TunerModel: PersonSwitchParticipant {
    /// As everything is built for `person`, the launch tuning counts only
    /// if it was theirs. The tuner's sound and reference tone go on.
    func take(_ stage: PersonSwitch.Stage, toward person: Person?) {
        guard stage == .building else { return }
        practicing = person?.id
        let tunedAt = tunedBy == practicing ? launch.tunedAt : nil
        if launchTunedAt != tunedAt { launchTunedAt = tunedAt }
    }
}
