import AudioEngine
import Testing
import Tuner

/// The input the tuner's screens share: started once for the first to
/// open, as the microphone may be heard, and stopped with the last.
@MainActor
struct TunerInputTests {
    /// An input that taps once a start, as `LiveInput` does, counting a
    /// start over a tap still on: the second tap, which the input refuses.
    private final class TappedInput: SampleSource {
        /// The engine refused to start once the input was tapped.
        struct EngineWontStart: Error {}

        /// Whether a start fails after its tap, as `LiveInput`'s does when
        /// its engine won't start.
        var failsAfterTapping = false
        private(set) var starts = 0
        private(set) var stops = 0
        private(set) var secondTaps = 0
        private var isTapped = false
        private var deviceChanged: (@MainActor @Sendable () -> Void)?

        func start(
            receive: @escaping @Sendable ([Float], Double) -> Void,
            deviceChanged: @escaping @MainActor @Sendable () -> Void
        ) throws {
            starts += 1
            if isTapped { secondTaps += 1 }
            isTapped = true
            self.deviceChanged = deviceChanged
            if failsAfterTapping { throw EngineWontStart() }
        }

        /// The device changes under the input, as an audio interface is
        /// plugged in: its engine stopped itself, as `LiveInput`'s does.
        func changeDevice() {
            deviceChanged?()
        }

        func stop() {
            stops += 1
            isTapped = false
        }
    }

    private static let ignore: @Sendable ([Float], Double) -> Void = { _, _ in }

    @Test func theFirstScreenToOpenStartsTheInputOnceAllowed() async throws {
        // Arrange
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { true })

        // Act
        let opening = input.open()
        try await input.start(receive: Self.ignore)

        // Assert
        #expect(opening == .startsTheInput)
        #expect(source.starts == 1)
        #expect(input.listening == .listening(screens: 1, reading: nil))
    }

    @Test func aMicrophoneRefusedStartsNothingAndSaysSo() async throws {
        // Arrange
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { false })

        // Act
        _ = input.open()
        try await input.start(receive: Self.ignore)

        // Assert
        #expect(source.starts == 0)
        #expect(input.listening == .unavailable(screens: 1, .microphoneNotAllowed))
    }

    @Test func aStartAnsweredAfterTheLastScreenClosedStartsNothing() async throws {
        // Arrange: the only screen closed while the microphone was asked for
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { true })
        _ = input.open()
        try input.close()

        // Act: the answer
        try await input.start(receive: Self.ignore)

        // Assert
        #expect(source.starts == 0)
        #expect(input.listening == .closed(lastFailure: nil))
    }

    @Test func theLastScreenClosingStopsTheInput() async throws {
        // Arrange: two screens hearing it
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { true })
        _ = input.open()
        try await input.start(receive: Self.ignore)
        _ = input.open()

        // Act: one closes, then the other
        try input.close()
        let stopsWithOneOpen = source.stops
        try input.close()

        // Assert
        #expect(stopsWithOneOpen == 0)
        #expect(source.stops == 1)
        #expect(input.listening == .closed(lastFailure: nil))
    }

    /// How a screen opens again after the input's start failed.
    enum OpeningAgain: CaseIterable, Sendable {
        /// Another opens beside the one still saying why.
        case besideTheFirst
        /// The first closes, and one opens.
        case afterTheFirstClosed
    }

    @Test(arguments: OpeningAgain.allCases)
    func aStartThatFailedLeavesNoTapForTheNext(_ again: OpeningAgain) async throws {
        // Arrange: a start that tapped the input, then failed
        let source = TappedInput()
        source.failsAfterTapping = true
        let input = TunerInput(source: source, mayListen: { true })
        _ = input.open()
        try await input.start(receive: Self.ignore)
        let failed = input.listening.failure
        source.failsAfterTapping = false

        // Act: a screen opens again, starting the input
        if again == .afterTheFirstClosed { try input.close() }
        _ = input.open()
        try await input.start(receive: Self.ignore)

        // Assert: heard, never tapped twice
        #expect(failed == .noInput)
        #expect(source.starts == 2)
        #expect(source.secondTaps == 0)
        #expect(input.listening.isListening)
    }

    @Test func aDeviceChangeStartsTheHeardInputAgain() async throws {
        // Arrange: heard
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { true })
        _ = input.open()
        try await input.start(receive: Self.ignore)

        // Act: an interface plugged in
        source.changeDevice()

        // Assert: stopped and started again, on one tap, heard
        #expect(source.stops == 1)
        #expect(source.starts == 2)
        #expect(source.secondTaps == 0)
        #expect(input.listening == .listening(screens: 1, reading: nil))
    }

    @Test func anotherInputChosenStartsTheHeardInputAgain() async throws {
        // Arrange: heard
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { true })
        _ = input.open()
        try await input.start(receive: Self.ignore)

        // Act: Settings choosing input 2
        input.inputChannelChanged()

        // Assert: stopped and started again, on one tap, heard
        #expect(source.stops == 1, "the input it heard stopped")
        #expect(source.starts == 2, "started again, on the input chosen")
        #expect(source.secondTaps == 0)
        #expect(input.listening == .listening(screens: 1, reading: nil))
    }

    @Test func anotherInputChosenWithNoScreenOpenStartsNothing() {
        // Arrange
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { true })

        // Act
        input.inputChannelChanged()

        // Assert: the next screen's start hears it
        #expect(source.starts == 0)
        #expect(input.listening == .closed(lastFailure: nil))
    }

    @Test func aDeviceChangeLeavingNoInputSaysSo() async throws {
        // Arrange: heard, then the only input unplugged
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { true })
        _ = input.open()
        try await input.start(receive: Self.ignore)
        source.failsAfterTapping = true

        // Act
        source.changeDevice()

        // Assert: the problem, with nothing left tapped
        #expect(input.listening == .unavailable(screens: 1, .noInput))
        #expect(source.stops == 2)
    }

    @Test func aDeviceChangeWithNoInputHearsTheOnePluggedIn() async throws {
        // Arrange: no input to hear
        let source = TappedInput()
        source.failsAfterTapping = true
        let input = TunerInput(source: source, mayListen: { true })
        _ = input.open()
        try await input.start(receive: Self.ignore)
        source.failsAfterTapping = false

        // Act: one plugged in
        source.changeDevice()

        // Assert
        #expect(input.listening == .listening(screens: 1, reading: nil))
        #expect(source.secondTaps == 0)
    }

    @Test func aDeviceChangeAfterTheLastScreenClosedStartsNothing() async throws {
        // Arrange: heard, then closed
        let source = TappedInput()
        let input = TunerInput(source: source, mayListen: { true })
        _ = input.open()
        try await input.start(receive: Self.ignore)
        try input.close()

        // Act
        source.changeDevice()

        // Assert
        #expect(source.starts == 1)
        #expect(input.listening == .closed(lastFailure: nil))
    }
}
