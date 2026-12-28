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

    @Test func whatTheInputHearsWhileTheReferenceRingsIsNotTheGuitar() {
        // Arrange
        let reference = OwnReference(soundingUntil: Self.ringsUntil)

        // Act
        let heard = reference.guitar(in: Self.theReference, at: Self.plucked + .seconds(2))

        // Assert
        #expect(heard == nil)
    }

    @Test func theGuitarIsReadOnceTheReferenceHasStopped() {
        // Arrange
        let reference = OwnReference(soundingUntil: Self.ringsUntil)
        let guitar = TunerReading(hertz: 112)

        // Act
        let heard = reference.guitar(in: guitar, at: Self.ringsUntil + .seconds(1))

        // Assert
        #expect(heard == guitar)
    }

    @Test(arguments: [OwnReference(), OwnReference(soundingUntil: nil)])
    func aReferenceTheInputCantHearLeavesTheGuitarRead(reference: OwnReference) {
        // Arrange: headphones on, or the guitar in an interface's input
        let guitar = TunerReading(hertz: 112)

        // Act
        let heard = reference.guitar(in: guitar, at: Self.plucked + .seconds(2))

        // Assert
        #expect(heard == guitar)
    }

    @Test func theTunerTheAppOpensOnDoesntCountTheReferenceAsTheGuitarTuned() {
        // Arrange: the A string heard sharp, then the reference plucked
        // and heard in tune through the microphone
        var tuning = LaunchTuning()
        tuning.hear(TunerReading(hertz: 112))
        let reference = OwnReference(soundingUntil: Self.ringsUntil)
        tuning.hear(reference.guitar(in: Self.theReference, at: Self.plucked + .seconds(1)))

        // Act: left for Today
        tuning.leave(at: .now)

        // Assert: the guitar's string was sharp
        #expect(tuning.tunedAt == nil)
    }
}
