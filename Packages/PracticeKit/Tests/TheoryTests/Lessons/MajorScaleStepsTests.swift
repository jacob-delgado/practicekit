import Testing
import Theory

/// The major scale lesson's figure: the scale up the low E string from
/// the open string, numbered 1 to 8, its steps between.
struct MajorScaleStepsTests {
    @Test func theNotesRunFromTheOpenLowEToFret12NumberedOneToEight() {
        // Act
        let notes = MajorScaleSteps.onTheLowE

        // Assert
        #expect(notes.map(\.fret) == [0, 2, 4, 5, 7, 9, 11, 12])
        #expect(notes.map(\.number) == Array(1...8))
    }

    @Test func theStepsBetweenAreWholeWholeHalfWholeWholeWholeHalf() {
        // Act
        let steps = MajorScaleSteps.steps

        // Assert
        #expect(steps.map(\.rawValue).joined() == "WWHWWWH")
    }
}
