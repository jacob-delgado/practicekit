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

    @Test(arguments: [
        (9, ScaleType.naturalMinor, ScaleType.minorPentatonic, ["B", "F"], 0),
        (0, .major, .majorPentatonic, ["F", "B"], 0),
        // At the nut its stretch moves the whole position up an octave
        (5, .naturalMinor, .minorPentatonic, ["G", "D♭"], 12),
    ])
    func aMajorOrMinorPositionIsItsPentatonicsBoxWithTwoNotesAdded(
        key: Int, type: ScaleType, pentatonic: ScaleType, added: [String], frets: Int
    ) throws {
        // Arrange
        let step = ScaleStep(Scale(key: PitchClass(key), type: type), .number(1))

        // Act
        let box = try #require(step.pentatonicBox)

        // Assert
        #expect(box.step == ScaleStep(Scale(key: PitchClass(key), type: pentatonic), .number(1)))
        #expect(box.added == added)
        #expect(box.frets == frets)
    }

    @Test(arguments: [
        ScaleStep(Scale(key: PitchClass(9), type: .dorian), .number(1)),
        ScaleStep(Scale(key: PitchClass(9), type: .minorPentatonic), .number(1)),
        ScaleStep(Scale(key: PitchClass(9), type: .naturalMinor), .open),
    ])
    func onlyAMajorOrMinorNumberedPositionIsBuiltOnABox(step: ScaleStep) {
        // Act & Assert: a mode is said against its major or minor instead
        #expect(step.pentatonicBox == nil)
    }

    @Test(arguments: [ScaleType.major, .naturalMinor])
    func everyMajorAndMinorPositionInEveryKeyIsBuiltOnItsBox(type: ScaleType) {
        // Arrange
        let steps = (0..<12).flatMap { key in
            (1...5).map { ScaleStep(Scale(key: PitchClass(key), type: type), .number($0)) }
        }

        // Act
        let unbuilt = steps.filter { $0.pentatonicBox == nil }.map(\.id)

        // Assert
        #expect(unbuilt.isEmpty)
    }
}
