import Testing
import Tuner

/// The tuner's reference string, played from the speakers into the Mac's
/// microphone: heard as the A string in tune, it showed the guitar in
/// tune and, at the tuner the app opens on, counted the guitar tuned.
struct OwnReferenceTests {
    private static let plucked = ContinuousClock.now
    private static let ringsUntil = plucked + .seconds(4)
    /// The reference's own A, in tune.
    private static let theReference = TunerReading(hertz: 110)

    @Test(arguments: [
        (Duration.seconds(-2), true), (.milliseconds(100), true), (.milliseconds(300), false),
    ])
    func theReferenceMayBeHeardUntilAQuarterSecondAfterItEnds(
        sinceItEnded: Duration, heard: Bool
    ) {
        // Arrange: the Mac's microphone, the sound out of its speakers
        let reference = OwnReference(soundingUntil: Self.ringsUntil, inputHearsTheOutput: true)
        let now = Self.ringsUntil + sinceItEnded

        // Act
        let mayBeTheReference = reference.mayBeHeard(at: now)
        let guitar = reference.guitar(in: Self.theReference, at: now)

        // Assert
        #expect(mayBeTheReference == heard)
        #expect(guitar == (heard ? nil : Self.theReference))
    }

    @Test(arguments: [
        OwnReference.notPlucked,
        OwnReference(soundingUntil: nil, inputHearsTheOutput: true),
        OwnReference(soundingUntil: ringsUntil, inputHearsTheOutput: false),
    ])
    func aReferenceTheInputCantHearLeavesTheGuitarRead(reference: OwnReference) {
        // Arrange: none plucked, one that didn't sound, or one out of
        // headphones, or with the guitar in an interface's input
        let guitar = TunerReading(hertz: 112)
        let now = Self.plucked + .seconds(2)

        // Act
        let heard = reference.guitar(in: guitar, at: now)

        // Assert
        #expect(heard == guitar)
        #expect(!reference.mayBeHeard(at: now))
    }

    @Test func theTunerTheAppOpensOnDoesntCountTheReferenceAsTheGuitarTuned() {
        // Arrange: the A string heard sharp, then the reference plucked
        // and heard in tune through the microphone
        var tuning = LaunchTuning()
        tuning.hear(TunerReading(hertz: 112))
        let reference = OwnReference(soundingUntil: Self.ringsUntil, inputHearsTheOutput: true)
        tuning.hear(reference.guitar(in: Self.theReference, at: Self.plucked + .seconds(1)))

        // Act: left for Today
        tuning.leave(at: .now)

        // Assert: the guitar's string was sharp
        #expect(tuning.tunedAt == nil)
    }
}
