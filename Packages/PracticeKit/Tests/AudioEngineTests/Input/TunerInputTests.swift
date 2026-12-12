import AudioEngine
import Testing
import Tuner

/// The input the tuner's screens share: started once for the first to
/// open, as the microphone may be heard, and stopped with the last.
@MainActor
struct TunerInputTests {
    /// An input that taps once a start, as `LiveInput` does, counting a
    /// start over a tap still on: the second tap, which crashes the app.
    private final class TappedInput: SampleSource {
        private(set) var starts = 0
        private(set) var stops = 0
        private(set) var secondTaps = 0
        private var isTapped = false

        func start(receive: @escaping @Sendable ([Float], Double) -> Void) throws {
            starts += 1
            if isTapped { secondTaps += 1 }
            isTapped = true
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
}
