import AVFoundation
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
    /// The pitch of A; 440 Hz unless the person changes it in Settings ›
    /// Advanced.
    var reference: Double { AppSettings.tuningPitchHertz }
    /// The tuning to tune to; a song's own when its player asks.
    var tuning = GuitarTuning.standard
    /// The tuning's strings, low first.
    var strings: [GuitarString] {
        GuitarString.tuning(midi: tuning.midi, names: tuning.stringNames)
    }
    private let source: any SampleSource
    /// Whether `source` may be heard: by default, whether the person allows
    /// the microphone, asked the first time.
    private let mayListen: @MainActor () async -> Bool
    private let tone: ReferenceTone
    private var quietBlocks = 0

    init(
        source: any SampleSource, silentReference: Bool = false,
        mayListen: @escaping @MainActor () async -> Bool = TunerModel.microphoneAllowed
    ) {
        self.source = source
        self.mayListen = mayListen
        tone = ReferenceTone(silent: silentReference)
    }

    /// Starts listening, asking for the microphone the first time.
    func start() async {
        guard !isListening else { return }
        guard await mayListen() else {
            state = .unavailable(.microphoneNotAllowed)
            return
        }
        let detector = Detector()
        do {
            try source.start { [weak self] samples, rate in
                let pitch = detector.add(samples, rate: rate)
                Task { @MainActor [weak self] in self?.show(pitch) }
            }
            state = .listening(nil)
        } catch {
            state = .unavailable(.noInput)
        }
    }

    func stop() {
        guard isListening else { return }
        source.stop()
        state = .idle
    }

    func pluck(_ string: GuitarString) {
        tone.pluck(hertz: string.hertz * reference / 440)
    }

    private func show(_ hertz: Double?) {
        guard isListening else { return }
        if let hertz {
            state = .listening(TunerReading(hertz: hertz, reference: reference, strings: strings))
            quietBlocks = 0
        } else {
            quietBlocks += 1
            // Keep the last note on screen through a short gap; clear it after
            // about a second of silence.
            if quietBlocks > 20 { state = .listening(nil) }
        }
    }

    static func microphoneAllowed() async -> Bool {
        guard InputProblem.refusedMicrophone == nil else { return false }
        #if DEBUG
            if UITestLibrary.isActive { return true }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }
}

extension TunerModel {
    /// A tuner for previews in `tuning`, its reference strings silent, that
    /// hears `signal`; `allowed` false is a person who hasn't allowed the
    /// microphone; `pitch` is A's, set in the previews' settings. A
    /// string's reading shows from the first frame, already listening, so
    /// its input is never started: heard, the reading would arrive a few
    /// blocks after listening starts, after Xcode has taken its picture.
    static func preview(
        _ signal: SynthesizedInput.Signal, tuning: GuitarTuning = .standard, allowed: Bool = true,
        pitch: Double = 440
    ) -> TunerModel {
        UserDefaults.previews.set(pitch, forKey: AppSettings.tuningPitch)
        let model = TunerModel(
            source: SynthesizedInput(signal), silentReference: true, mayListen: { allowed })
        model.tuning = tuning
        if allowed, case .string(let hertz) = signal {
            model.state = .listening(
                TunerReading(hertz: hertz, reference: model.reference, strings: model.strings))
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
