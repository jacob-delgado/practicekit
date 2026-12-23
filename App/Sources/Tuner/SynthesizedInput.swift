import AudioEngine
import Foundation

/// What a tuner hears in a preview or under UI test: a synthesized string,
/// silence, or no input at all, so neither needs a microphone or a sound
/// device, nor asks the person for either.
@MainActor
final class SynthesizedInput: SampleSource {
    enum Signal {
        /// An open string sounding at `hertz`.
        case string(hertz: Double)
        /// Nothing played.
        case silence
        /// Nothing connected: starting fails.
        case unplugged

        /// The A string (110 Hz) played `cents` sharp, or flat when negative.
        static func aString(cents: Double) -> Signal {
            .string(hertz: 110 * pow(2, cents / 1_200))
        }
    }

    private struct Unplugged: Error {}

    private let signal: Signal
    private var task: Task<Void, Never>?

    init(_ signal: Signal) {
        self.signal = signal
    }

    func start(
        receive: @escaping @Sendable ([Float], Double) -> Void,
        deviceChanged: @escaping @MainActor @Sendable () -> Void
    ) throws {
        let hertz: Double
        switch signal {
        case .string(let sounding): hertz = sounding
        case .silence: hertz = 0
        case .unplugged: throw Unplugged()
        }
        let rate = 48_000.0
        task?.cancel()
        task = Task {
            var start = 0
            while !Task.isCancelled {
                let block = (start..<start + 2_048).map { frame in
                    Float(0.3 * sin(2 * .pi * hertz * Double(frame) / rate))
                }
                start += 2_048
                receive(block, rate)
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    func stop() {
        task?.cancel()
    }

    isolated deinit {
        task?.cancel()
    }
}
