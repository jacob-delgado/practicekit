import Testing
import Tuner

/// The tuner screens sharing one input: the first to open starts it, once,
/// it stops with the last to close, and what they show as it goes.
struct TunerListeningTests {
    private static let a110 = TuningTarget().reading(hertz: 110, pitchOfA: .standard)

    @Test func theFirstScreenToOpenStartsTheInput() {
        // Arrange
        var listening = TunerListening.closed(lastFailure: nil)

        // Act
        let starts = listening.open()

        // Assert
        #expect(starts == .startsTheInput)
        #expect(listening == .starting(screens: 1, lastFailure: nil))
    }

    @Test func aScreenOpeningWhileTheInputStartsStartsNothing() {
        // Arrange: the Tuner window asking for the microphone
        var listening = TunerListening.closed(lastFailure: nil)
        _ = listening.open()

        // Act: the Tune step opens before the answer
        let starts = listening.open()

        // Assert: one start, one tap on the input
        #expect(starts == .sharesTheInput)
        #expect(listening == .starting(screens: 2, lastFailure: nil))
    }

    @Test func aScreenOpeningOnAHeardInputStartsNothing() {
        // Arrange
        var listening = TunerListening.listening(screens: 1, reading: Self.a110)

        // Act
        let starts = listening.open()

        // Assert: the reading stays on the screen
        #expect(starts == .sharesTheInput)
        #expect(listening == .listening(screens: 2, reading: Self.a110))
    }

    @Test func theLastScreenClosingWhileTheInputStartsLeavesItOff() {
        // Arrange: the only screen asking for the microphone
        var listening = TunerListening.closed(lastFailure: nil)
        _ = listening.open()

        // Act: closed before the answer
        let stops = listening.close()

        // Assert: nothing to stop, and the answer starts nothing
        #expect(stops == .leavesTheInput)
        #expect(!listening.isStarting)
        #expect(listening == .closed(lastFailure: nil))
    }

    @Test func aStartAnsweredAfterAnotherBeganGoesOnOnce() {
        // Arrange: a screen closed during its start, another opened, and
        // the first start answered and heard
        var listening = TunerListening.closed(lastFailure: nil)
        _ = listening.open()
        _ = listening.close()
        _ = listening.open()
        listening.inputStarted()

        // Act: the second start answered
        let goesOn = listening.isStarting

        // Assert
        #expect(!goesOn)
    }

    @Test func aStartAnsweredAfterTheLastScreenClosedChangesNothing() {
        // Arrange: the only screen closed while the microphone was asked for
        var listening = TunerListening.starting(screens: 1, lastFailure: nil)
        _ = listening.close()

        // Act: the answer comes, heard or not
        listening.inputStarted()
        listening.couldNotListen(.microphoneNotAllowed)

        // Assert: the microphone stays off, and nothing is said
        #expect(listening == .closed(lastFailure: nil))
    }

    @Test(arguments: [TunerListening.Failure.microphoneNotAllowed, .noInput])
    func aStartThatFailedSaysWhyToTheScreensOpen(failure: TunerListening.Failure) {
        // Arrange
        var listening = TunerListening.starting(screens: 2, lastFailure: nil)

        // Act
        listening.couldNotListen(failure)

        // Assert
        #expect(listening == .unavailable(screens: 2, failure))
        #expect(listening.failure == failure)
    }

    @Test func aStartThatFailedIsTriedAgainByTheNextScreen() {
        // Arrange: the microphone refused
        var listening = TunerListening.closed(lastFailure: nil)
        _ = listening.open()
        listening.couldNotListen(.microphoneNotAllowed)

        // Act
        let starts = listening.open()

        // Assert: why the last start failed is said until this one answers
        #expect(starts == .startsTheInput)
        #expect(listening == .starting(screens: 2, lastFailure: .microphoneNotAllowed))
    }

    @Test func aStartThatFailedIsStillSaidAsTheLastScreenClosesAndOneOpens() {
        // Arrange: the microphone refused, and the screen closed
        var listening = TunerListening.unavailable(screens: 1, .microphoneNotAllowed)
        _ = listening.close()

        // Act
        let starts = listening.open()

        // Assert
        #expect(starts == .startsTheInput)
        #expect(listening.failure == .microphoneNotAllowed)
    }

    @Test func aStartHeardAfterOneFailedSaysNothingIsWrong() {
        // Arrange
        var listening = TunerListening.starting(screens: 1, lastFailure: .noInput)

        // Act
        listening.inputStarted()

        // Assert
        #expect(listening == .listening(screens: 1, reading: nil))
        #expect(listening.failure == nil)
    }

    @Test func theOnlyScreenClosingStopsTheInput() {
        // Arrange
        var listening = TunerListening.listening(screens: 1, reading: Self.a110)

        // Act
        let stops = listening.close()

        // Assert
        #expect(stops == .stopsTheInput)
        #expect(listening == .closed(lastFailure: nil))
    }

    @Test func aScreenClosingWhileAnotherIsOpenKeepsTheInput() {
        // Arrange: the Tuner window open, then the tuner the app opens on
        var listening = TunerListening.listening(screens: 1, reading: nil)
        _ = listening.open()

        // Act: the tuner the app opens on left
        let stops = listening.close()

        // Assert
        #expect(stops == .leavesTheInput)
        #expect(listening == .listening(screens: 1, reading: nil))
    }

    @Test func theLastOfSeveralClosingStopsTheInput() {
        // Arrange: two open, one closed
        var listening = TunerListening.listening(screens: 2, reading: nil)
        _ = listening.close()

        // Act
        let stops = listening.close()

        // Assert
        #expect(stops == .stopsTheInput)
    }

    @Test func aCloseWithNoneOpenLeavesTheNextOpenTheOnlyOne() {
        // Arrange: closed once more than opened
        var listening = TunerListening.closed(lastFailure: nil)
        _ = listening.close()
        _ = listening.open()
        listening.inputStarted()

        // Act
        let stops = listening.close()

        // Assert: the screen opened after was the only one
        #expect(stops == .stopsTheInput)
    }

    @Test func theLastScreenClosingWhileUnavailableKeepsSayingWhy() {
        // Arrange
        var listening = TunerListening.unavailable(screens: 2, .noInput)
        _ = listening.close()

        // Act
        let stops = listening.close()

        // Assert: nothing heard to stop
        #expect(stops == .leavesTheInput)
        #expect(listening == .closed(lastFailure: .noInput))
    }

    @Test func aReadingShowsOnlyWhileListening() {
        // Arrange
        var listening = TunerListening.listening(screens: 1, reading: nil)
        var starting = TunerListening.starting(screens: 1, lastFailure: nil)

        // Act
        listening.heard(Self.a110)
        starting.heard(Self.a110)

        // Assert
        #expect(listening.reading == Self.a110)
        #expect(starting.reading == nil)
    }
}
