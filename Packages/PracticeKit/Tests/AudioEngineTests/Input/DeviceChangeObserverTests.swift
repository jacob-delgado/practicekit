import AVFoundation
import AudioEngine
import Testing

/// Hearing that the sound devices changed under an engine, as an audio
/// interface is plugged in or out: told on the main actor, for that
/// engine alone.
@MainActor
struct DeviceChangeObserverTests {
    /// A count of what the observer told, kept on the main actor.
    private final class Told {
        var times = 0
    }

    /// Lets the main actor run what was sent to it until `told` has
    /// heard once, or a hundred turns go by.
    private static func settle(_ told: Told) async {
        for _ in 0..<100 where told.times == 0 { await Task.yield() }
    }

    @Test func itsEnginesDeviceChangeIsToldOnTheMainActor() async {
        // Arrange
        let engine = AVAudioEngine()
        let told = Told()
        let observer = DeviceChangeObserver(engine: engine) { told.times += 1 }

        // Act: as the engine posts it, from its own queue
        await Task.detached {
            NotificationCenter.default.post(
                name: .AVAudioEngineConfigurationChange, object: engine)
        }.value
        await Self.settle(told)

        // Assert
        #expect(told.times == 1)
        withExtendedLifetime(observer) {}
    }

    @Test func anotherEnginesDeviceChangeIsNotItsOwn() async {
        // Arrange
        let engine = AVAudioEngine()
        let told = Told()
        let observer = DeviceChangeObserver(engine: engine) { told.times += 1 }

        // Act: another engine's change, then its own
        NotificationCenter.default.post(
            name: .AVAudioEngineConfigurationChange, object: AVAudioEngine())
        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: engine)
        await Self.settle(told)

        // Assert: told once, of its own
        #expect(told.times == 1)
        withExtendedLifetime(observer) {}
    }
}

/// Hearing that the Mac's default sound input changed, which an input
/// that found none to hear can't hear from its engine.
@MainActor
struct DefaultInputObserverTests {
    @Test func coreAudioTakesTheListenerAndLetsItGo() {
        // Act & Assert: listening, then let go as the observer goes
        #expect(throws: Never.self) {
            let observer = try DefaultInputObserver {}
            withExtendedLifetime(observer) {}
        }
    }
}
