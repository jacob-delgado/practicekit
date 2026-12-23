import Testing
import Tuner

/// The tuner screens sharing one input: the first to open starts it, once,
/// it stops with the last to close, and what they show as it goes.
struct TunerListeningTests {
    private typealias Refusal = TunerListening.Refusal
    private static let a110 = TuningTarget().reading(hertz: 110, pitchOfA: .standard)

    /// What `change` was refused for on `listening`, or nil once taken.
    private static func refusal(
        of change: (inout TunerListening) throws(Refusal) -> Void,
        on listening: inout TunerListening
    ) -> Refusal? {
        do {
            try change(&listening)
            return nil
        } catch {
            return error
        }
    }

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

    @Test func theLastScreenClosingWhileTheInputStartsLeavesItOff() throws {
        // Arrange: the only screen asking for the microphone
        var listening = TunerListening.closed(lastFailure: nil)
        _ = listening.open()

        // Act: closed before the answer
        let stops = try listening.close()

        // Assert: nothing to stop, and the answer starts nothing
        #expect(stops == .leavesTheInput)
        #expect(!listening.isStarting)
        #expect(listening == .closed(lastFailure: nil))
    }

    @Test func aStartAnsweredAfterAnotherBeganGoesOnOnce() throws {
        // Arrange: a screen closed during its start, another opened, and
        // the first start answered and heard
        var listening = TunerListening.closed(lastFailure: nil)
        _ = listening.open()
        _ = try listening.close()
        _ = listening.open()
        try listening.inputStarted()

        // Act: the second start answered
        let goesOn = listening.isStarting

        // Assert
        #expect(!goesOn)
    }

    @Test func anAnswerToAStartNoLongerGoingOnIsRefused() throws {
        // Arrange: the only screen closed while the microphone was asked for
        var listening = TunerListening.starting(screens: 1, lastFailure: nil)
        _ = try listening.close()

        // Act: the answer comes, heard or not
        let heard = Self.refusal(
            of: { shared throws(Refusal) in try shared.inputStarted() }, on: &listening)
        let failed = Self.refusal(
            of: { shared throws(Refusal) in try shared.couldNotListen(.microphoneNotAllowed) },
            on: &listening)

        // Assert: the microphone stays off, and nothing is said
        #expect(heard == .noStartGoingOn)
        #expect(failed == .noStartGoingOn)
        #expect(listening == .closed(lastFailure: nil))
    }

    @Test(arguments: [TunerListening.Failure.microphoneNotAllowed, .noInput])
    func aStartThatFailedSaysWhyToTheScreensOpen(failure: TunerListening.Failure) throws {
        // Arrange
        var listening = TunerListening.starting(screens: 2, lastFailure: nil)

        // Act
        try listening.couldNotListen(failure)

        // Assert
        #expect(listening == .unavailable(screens: 2, failure))
        #expect(listening.failure == failure)
    }

    @Test func aStartThatFailedIsTriedAgainByTheNextScreen() throws {
        // Arrange: the microphone refused
        var listening = TunerListening.closed(lastFailure: nil)
        _ = listening.open()
        try listening.couldNotListen(.microphoneNotAllowed)

        // Act
        let starts = listening.open()

        // Assert: why the last start failed is said until this one answers
        #expect(starts == .startsTheInput)
        #expect(listening == .starting(screens: 2, lastFailure: .microphoneNotAllowed))
    }

    @Test func aStartThatFailedIsStillSaidAsTheLastScreenClosesAndOneOpens() throws {
        // Arrange: the microphone refused, and the screen closed
        var listening = TunerListening.unavailable(screens: 1, .microphoneNotAllowed)
        _ = try listening.close()

        // Act
        let starts = listening.open()

        // Assert
        #expect(starts == .startsTheInput)
        #expect(listening.failure == .microphoneNotAllowed)
    }

    @Test func aStartHeardAfterOneFailedSaysNothingIsWrong() throws {
        // Arrange
        var listening = TunerListening.starting(screens: 1, lastFailure: .noInput)

        // Act
        try listening.inputStarted()

        // Assert
        #expect(listening == .listening(screens: 1, reading: nil))
        #expect(listening.failure == nil)
    }

    @Test func theOnlyScreenClosingStopsTheInput() throws {
        // Arrange
        var listening = TunerListening.listening(screens: 1, reading: Self.a110)

        // Act
        let stops = try listening.close()

        // Assert
        #expect(stops == .stopsTheInput)
        #expect(listening == .closed(lastFailure: nil))
    }

    @Test func aScreenClosingWhileAnotherIsOpenKeepsTheInput() throws {
        // Arrange: the Tuner window open, then the tuner the app opens on
        var listening = TunerListening.listening(screens: 1, reading: nil)
        _ = listening.open()

        // Act: the tuner the app opens on left
        let stops = try listening.close()

        // Assert
        #expect(stops == .leavesTheInput)
        #expect(listening == .listening(screens: 1, reading: nil))
    }

    @Test func theLastOfSeveralClosingStopsTheInput() throws {
        // Arrange: two open, one closed
        var listening = TunerListening.listening(screens: 2, reading: nil)
        _ = try listening.close()

        // Act
        let stops = try listening.close()

        // Assert
        #expect(stops == .stopsTheInput)
    }

    @Test func aCloseWithNoneOpenIsRefused() {
        // Arrange: every screen closed, the last start having failed
        var listening = TunerListening.closed(lastFailure: .noInput)

        // Act: closed once more than opened
        let refused = Self.refusal(
            of: { shared throws(Refusal) in _ = try shared.close() }, on: &listening)

        // Assert: the next screen to open is the only one, told why
        #expect(refused == .noScreenOpen)
        #expect(listening == .closed(lastFailure: .noInput))
    }

    @Test func theLastScreenClosingWhileUnavailableKeepsSayingWhy() throws {
        // Arrange
        var listening = TunerListening.unavailable(screens: 2, .noInput)
        _ = try listening.close()

        // Act
        let stops = try listening.close()

        // Assert: nothing heard to stop
        #expect(stops == .leavesTheInput)
        #expect(listening == .closed(lastFailure: .noInput))
    }

    @Test func aReadingShowsOnlyWhileListening() throws {
        // Arrange
        var listening = TunerListening.listening(screens: 1, reading: nil)
        var starting = TunerListening.starting(screens: 1, lastFailure: nil)

        // Act
        try listening.heard(Self.a110)
        let refused = Self.refusal(
            of: { shared throws(Refusal) in try shared.heard(Self.a110) }, on: &starting)

        // Assert
        #expect(listening.reading == Self.a110)
        #expect(refused == .notListening)
        #expect(starting == .starting(screens: 1, lastFailure: nil))
    }

    @Test(arguments: [1, 3])
    func aDeviceChangeWhileHeardStartsTheInputAgain(screens: Int) {
        // Arrange: an audio interface plugged in under a tuner showing A
        var listening = TunerListening.listening(screens: screens, reading: Self.a110)

        // Act
        let change = listening.deviceChanged()

        // Assert: started again for every screen open, the old reading gone
        #expect(change == .restartsTheInput)
        #expect(listening == .starting(screens: screens, lastFailure: nil))
    }

    @Test func aDeviceChangeWithNoInputTriesTheDeviceThereIsNow() {
        // Arrange: no input to hear, then one plugged in
        var listening = TunerListening.unavailable(screens: 2, .noInput)

        // Act
        let change = listening.deviceChanged()

        // Assert: why it failed still said while it starts
        #expect(change == .restartsTheInput)
        #expect(listening == .starting(screens: 2, lastFailure: .noInput))
    }

    @Test(arguments: [
        TunerListening.closed(lastFailure: nil), .closed(lastFailure: .noInput),
        .starting(screens: 1, lastFailure: nil),
        .unavailable(screens: 1, .microphoneNotAllowed),
    ])
    func aDeviceChangeLeavesWhatNoDeviceChanges(_ before: TunerListening) {
        // Arrange: off, starting already, or refused the microphone
        var listening = before

        // Act
        let change = listening.deviceChanged()

        // Assert
        #expect(change == .leavesTheInput)
        #expect(listening == before)
    }

    @Test(arguments: [nil, TunerListening.Failure.noInput])
    func aDeviceChangedInputIsHeardAgainOrSaysWhyNot(failure: TunerListening.Failure?) throws {
        // Arrange: heard, then the device changed under it
        var listening = TunerListening.listening(screens: 1, reading: Self.a110)
        _ = listening.deviceChanged()

        // Act: the start again answered
        if let failure {
            try listening.couldNotListen(failure)
        } else {
            try listening.inputStarted()
        }

        // Assert: listening, or the problem with what puts it right
        let expected: TunerListening =
            failure.map { .unavailable(screens: 1, $0) } ?? .listening(screens: 1, reading: nil)
        #expect(listening == expected)
    }
}
