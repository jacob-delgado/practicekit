import AudioEngine
import Foundation
import Observation
import Synchronization
import Theory
import Tuner

/// The tuner: listens to the guitar, shows the latest reading, and plays
/// reference strings. One for the app, shared by its windows.
@MainActor
@Observable
final class TunerModel {
    /// Not listening, listening (with the latest reading, if a note is
    /// sounding), or unable to listen and why. One value, so the tuner never
    /// shows a problem while listening.
    enum State: Equatable {
        case idle
        case listening(TunerReading?)
        case unavailable(InputProblem)
    }

    private(set) var state = State.idle

    /// The latest reading while listening.
    var reading: TunerReading? {
        if case .listening(let reading) = state { reading } else { nil }
    }

    var isListening: Bool {
        if case .listening = state { true } else { false }
    }

    /// Why the tuner cannot listen, if it cannot.
    var problem: InputProblem? {
        if case .unavailable(let problem) = state { problem } else { nil }
    }
    /// The pitch of A4 in hertz, as the app's settings give it: 440 unless
    /// the person changes it in Settings › Advanced.
    var pitchOfA: PitchOfA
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
    /// When the guitar was in tune at the tuner the app opened on: every
    /// window's plan made within the hour after leaves Tune out.
    private(set) var launchTunedAt: Date?
    private let source: any SampleSource
    /// Whether `source` may be heard: by default, whether the person allows
    /// the microphone, asked the first time.
    private let mayListen: @MainActor () async -> Bool
    private let tone: ReferenceTone
    private var quietBlocks = 0
    /// The screens showing the tuner, which share its input.
    @ObservationIgnored private var screens = TunerScreens()

    init(
        source: any SampleSource, pitchOfA: PitchOfA, silentReference: Bool = false,
        mayListen: @escaping @MainActor () async -> Bool = InputProblem.microphoneAllowed
    ) {
        self.source = source
        self.pitchOfA = pitchOfA
        self.mayListen = mayListen
        tone = ReferenceTone(silent: silentReference)
    }

    /// A screen showing the tuner opened: the first starts listening,
    /// asking for the microphone the first time, and so does one opening
    /// after listening couldn't start.
    func open() {
        guard screens.open() else { return }
        // Not the screen's own task: the microphone's prompt can outlast
        // the screen that asked, and the start asks after it whether a
        // screen is still open to hear.
        Task { await start() }
    }

    /// Starts listening, once the microphone is allowed, unless every
    /// screen closed while it was asked for, or another start heard the
    /// input first: a second tap on the input would crash the app.
    private func start() async {
        let allowed = await mayListen()
        guard screens.isStarting else { return }
        guard allowed else {
            screens.finishStart(hearing: false)
            state = .unavailable(.microphoneNotAllowed)
            return
        }
        let detector = Detector()
        do {
            try source.start { [weak self] samples, rate in
                let pitch = detector.add(samples, rate: rate)
                Task { @MainActor [weak self] in self?.show(pitch) }
            }
            screens.finishStart(hearing: true)
            state = .listening(nil)
        } catch {
            screens.finishStart(hearing: false)
            state = .unavailable(.noInput)
        }
    }

    /// A screen showing the tuner closed: listening stops with the last,
    /// so the Tuner window keeps hearing as a Tune step ends.
    func close() {
        guard screens.close() else { return }
        source.stop()
        state = .idle
    }

    /// The person clicked `string`: its note plays, and it alone is
    /// measured from until Auto or another tuning.
    func pick(_ string: GuitarString) {
        target.choose(.string(string))
        tone.pluck(hertz: string.hertz(pitchOfA: pitchOfA))
    }

    /// Finds the string played again.
    func chooseAuto() {
        target.choose(.auto)
    }

    /// The person pressed "I'm in Tune" at the tuner the app opened on.
    func tunedAtLaunch() {
        launch.sayTuned(at: .now)
        launchTunedAt = launch.tunedAt
    }

    /// The person left the tuner the app opened on for another screen:
    /// the guitar is in tune if the last string heard was.
    func leftLaunchTuner() {
        launch.leave(at: .now)
        launchTunedAt = launch.tunedAt
    }

    private func show(_ hertz: Double?) {
        guard isListening else { return }
        if let hertz {
            let reading = target.reading(hertz: hertz, pitchOfA: pitchOfA)
            state = .listening(reading)
            launch.hear(reading)
            quietBlocks = 0
        } else {
            quietBlocks += 1
            // Keep the last note on screen through a short gap; clear it after
            // about a second of silence.
            if quietBlocks > 20 { state = .listening(nil) }
        }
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
    static func preview(
        _ signal: SynthesizedInput.Signal, tuning: GuitarTuning = .standard,
        chosenString: Int? = nil, allowed: Bool = true, pitch: PitchOfA = .standard
    ) -> TunerModel {
        let model = TunerModel(
            source: SynthesizedInput(signal), pitchOfA: pitch, silentReference: true,
            mayListen: { allowed })
        model.tuning = tuning
        if let string = tuning.strings.first(where: { $0.number == chosenString }) {
            model.target.choose(.string(string))
        }
        if allowed, case .string(let hertz) = signal {
            // Heard already, as by a screen open before: the preview's own
            // screen opening starts nothing.
            if model.screens.open() { model.screens.finishStart(hearing: true) }
            model.state = .listening(model.target.reading(hertz: hertz, pitchOfA: pitch))
        }
        return model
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
