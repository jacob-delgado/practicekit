import AudioEngine
import Testing

/// The input the screens beside the guitar show follows the Mac's: read
/// once as a screen appeared, an interface plugged in with the Tuner open
/// offered no choice of its inputs until the Tuner was opened again.
@MainActor
struct MacInputTests {
    /// What the Mac's chosen input reads as, changed by the test as a
    /// person plugs in an interface, and the change Core Audio would tell.
    private final class Mac {
        var reading = MacInput.Reading(name: "MacBook Pro Microphone", inputCount: 1)
        var tell: (@MainActor @Sendable () -> Void)?
    }

    @Test func anInterfacePluggedInIsReadAsTheMacsInputChanges() throws {
        // Arrange: the Mac's microphone, read as the app opens
        let mac = Mac()
        let input = MacInput(
            read: { mac.reading },
            watch: { changed in
                mac.tell = changed
                return mac
            })
        #expect(input.reading.inputCount == 1)

        // Act: a two-input interface plugged in, made the Mac's input
        mac.reading = .init(name: "USB Audio Interface", inputCount: 2)
        let tell = try #require(mac.tell)
        tell()

        // Assert
        #expect(input.reading == .init(name: "USB Audio Interface", inputCount: 2))
    }

    @Test func theInputKeepsItsListenerForAsLongAsItLives() {
        // Arrange: a listener the test doesn't keep, as the app's
        // Core Audio listener is removed as it goes
        final class Listener {}
        weak var listening: Listener?

        // Act
        let input = MacInput(
            read: { .init(name: "MacBook Pro Microphone", inputCount: 1) },
            watch: { _ in
                let listener = Listener()
                listening = listener
                return listener
            })

        // Assert: still there to hear an interface plugged in
        withExtendedLifetime(input) { #expect(listening != nil) }
    }

    @Test(arguments: [(nil, false), (1, false), (2, true), (4, true)])
    func onlyAnInputWithMoreThanOneOffersAChoice(inputCount: Int?, offers: Bool) {
        // Arrange
        let reading = MacInput.Reading(name: "Input", inputCount: inputCount)

        // Act
        let offersAChoice = reading.offersAChoice

        // Assert
        #expect(offersAChoice == offers)
    }

    @Test func anInputWhoseChangesCantBeWatchedIsReadOnce() {
        // Arrange
        struct Refused: Error {}

        // Act
        let input = MacInput(
            read: { .init(name: "USB Audio Interface", inputCount: 2) },
            watch: { _ in throw Refused() })

        // Assert
        #expect(input.reading.inputCount == 2)
    }
}
