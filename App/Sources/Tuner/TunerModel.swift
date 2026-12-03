import AVFoundation
import AudioEngine
import Foundation
import Observation
import Synchronization
import Tuner

/// The tuner: listens to the guitar, shows the latest reading, and plays
/// reference strings. One for the app, shared by its windows.
@MainActor
@Observable
final class TunerModel {
    private(set) var reading: TunerReading?
    private(set) var isListening = false
    private(set) var problem: String?
    /// The pitch of A; 440 Hz unless the person changes it.
    var reference = 440.0
    private let source: any SampleSource
    private let tone: ReferenceTone
    private var quietBlocks = 0

    init(source: any SampleSource, silentReference: Bool = false) {
        self.source = source
        tone = ReferenceTone(silent: silentReference)
    }

    /// Starts listening, asking for the microphone the first time.
    func start() async {
        guard !isListening else { return }
        guard await Self.microphoneAllowed() else {
            problem =
                "PracticeKit can't hear your guitar. Allow it in System Settings > Privacy & Security > Microphone."
            return
        }
        let detector = Detector()
        do {
            try source.start { [weak self] samples, rate in
                let pitch = detector.add(samples, rate: rate)
                Task { @MainActor [weak self] in self?.show(pitch) }
            }
            isListening = true
            problem = nil
        } catch {
            problem =
                "No input is connected. Plug in your guitar or choose an input in System Settings > Sound."
        }
    }

    func stop() {
        guard isListening else { return }
        source.stop()
        isListening = false
        reading = nil
    }

    func pluck(_ string: GuitarString) {
        tone.pluck(hertz: string.hertz * reference / 440)
    }

    private func show(_ hertz: Double?) {
        if let hertz {
            reading = TunerReading(hertz: hertz, reference: reference)
            quietBlocks = 0
        } else {
            quietBlocks += 1
            // Keep the last note on screen through a short gap; clear it after
            // about a second of silence.
            if quietBlocks > 20 { reading = nil }
        }
    }

    private static func microphoneAllowed() async -> Bool {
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
