import PracticeVocabulary
import Testing

struct MethodStepTests {
    @Test(arguments: [
        (MethodStep.tune, StepKind.tune), (.hearIt, .hearIt), (.coldRun, .song), (.song, .song),
        (.putBackTogether, .song), (.partMissedMost, .song), (.review, .review),
        (.eyesClosed, .eyesClosed), (.warmUp, .warmUp), (.scale, .scale),
        (.scaleFromMemory, .scale), (.chordChanges, .chordChanges), (.rest, .rest),
    ])
    func eachStepOfTheMethodIsShownAsItsKind(step: MethodStep, kind: StepKind) {
        // Act
        let shown = step.kind

        // Assert
        #expect(shown == kind)
    }

    /// The journal keeps a step by its raw value, so one shipped is never
    /// renamed or removed.
    @Test func theShippedStepsKeepTheirRawValues() {
        // Arrange
        let shipped = [
            "tune", "hearIt", "coldRun", "song", "putBackTogether", "partMissedMost", "review",
            "eyesClosed", "warmUp", "scale", "scaleFromMemory", "chordChanges", "rest",
        ]

        // Act
        let read = shipped.map(MethodStep.init(rawValue:))

        // Assert
        #expect(!read.contains(nil))
    }
}
