import Foundation
import Practice
import Testing
import Theory

struct ShapeLinkTests {
    private static let day = Date(timeIntervalSince1970: 1_800_000_000)
    private static let gMajorPentatonic = ScaleStep(
        Scale(key: PitchClass(7), type: .majorPentatonic), .number(1))
    private static let boxTwo = ScaleStep(
        Scale(key: PitchClass(9), type: .minorPentatonic), .number(2))

    @Test func aStepNamesThePassedScaleItsShapeIs() {
        // Arrange: box 1 passed first, then box 2
        let passed = ["9-minorPentatonic-1": Self.day, Self.boxTwo.id: Self.day + 86_400]

        // Act
        let link = Self.gMajorPentatonic.sameShape(amongPassed: passed)

        // Assert: box 2's shape, five frets lower
        #expect(link?.passed == Self.boxTwo)
        #expect(link?.passedOn == Self.day + 86_400)
        #expect(link?.frets == -5)
    }

    @Test func aStepIsNotItsOwnShapeLink() {
        // Arrange
        let passed = [Self.boxTwo.id: Self.day]

        // Act
        let link = Self.boxTwo.sameShape(amongPassed: passed)

        // Assert
        #expect(link == nil)
    }

    @Test func ofTwoPassedScalesOfTheShapeTheFirstPassedIsNamed() {
        // Arrange: C major pentatonic's box 1 is box 2's shape too, passed later
        let cMajor = ScaleStep(Scale(key: PitchClass(0), type: .majorPentatonic), .number(1))
        let passed = [cMajor.id: Self.day + 86_400, Self.boxTwo.id: Self.day]

        // Act
        let link = Self.gMajorPentatonic.sameShape(amongPassed: passed)

        // Assert
        #expect(link?.passed == Self.boxTwo)
    }

    @Test func aModesShapeIsItsHomesMajorOrMinorInThePosition() {
        // Arrange
        let dorian = ScaleStep(Scale(key: PitchClass(9), type: .dorian), .number(1))

        // Act
        let yardstick = dorian.yardstick

        // Assert: A natural minor's position 1, with F♯ for F
        #expect(yardstick == ScaleStep(Scale(key: PitchClass(9), type: .naturalMinor), .number(1)))
    }

    @Test func aScaleThatIsNoModeHasNoYardstick() {
        // Act & Assert
        #expect(Self.boxTwo.yardstick == nil)
    }
}
