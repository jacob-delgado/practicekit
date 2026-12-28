@preconcurrency import AVFoundation
import AudioEngine
import Synchronization
import Testing

/// The Mac's input, as the tuner hears it, on an engine in manual
/// rendering mode: no device is opened.
@MainActor
struct LiveInputTests {
    /// The blocks the input delivered, on the tap's thread: how many, and
    /// the loudest sample.
    private final class Heard: Sendable {
        private let heard = Mutex((blocks: 0, peak: Float(0)))

        var blocks: Int { heard.withLock { $0.blocks } }
        var peak: Float { heard.withLock { $0.peak } }

        func add(_ samples: [Float]) {
            heard.withLock {
                $0.blocks += 1
                $0.peak = max($0.peak, samples.map(abs).max() ?? 0)
            }
        }
    }

    @Test(arguments: [0, 1])
    func theTunerHearsTheInputSettingsChose(guitarIn: Int) async throws {
        // Arrange: a two-input interface, the guitar in one input, Settings
        // choosing it
        let interface = try TwoInputInterface(guitarIn: guitarIn)
        let input = LiveInput(engine: interface.engine) { .single(guitarIn) }
        let heard = Heard()
        try input.start(receive: { samples, _ in heard.add(samples) }, deviceChanged: {})

        // Act: played, then a minute at most for the input's tap, which
        // its own thread is handed: counted from here, as the test may
        // start long after the target's run did
        try interface.play()
        let limit = ContinuousClock.now + .seconds(60)
        while heard.blocks == 0, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }

        // Assert: the guitar heard, not the silent input
        #expect(heard.blocks > 0)
        #expect(heard.peak > 0.4)
        input.stop()
    }

    @Test func theTunerHearsAStereoPairFoldedToOne() async throws {
        // Arrange: a stereo pedal's sides at 0.5 in input 1 and 0.2 in
        // input 2, Settings choosing the pair
        let interface = try TwoInputInterface(input1: 0.5, input2: 0.2)
        let input = LiveInput(engine: interface.engine) { .stereoPair }
        let heard = Heard()
        try input.start(receive: { samples, _ in heard.add(samples) }, deviceChanged: {})

        // Act: played, then a minute at most for the input's tap, as
        // above
        try interface.play()
        let limit = ContinuousClock.now + .seconds(60)
        while heard.blocks == 0, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }

        // Assert: one note, the sides' average
        #expect(heard.blocks > 0)
        #expect(abs(heard.peak - 0.35) < 0.02, "peak \(heard.peak)")
        input.stop()
    }
}
