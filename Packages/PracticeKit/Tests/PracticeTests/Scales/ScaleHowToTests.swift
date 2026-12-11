import Foundation
import Practice
import Testing
import Theory

/// How to play a scale step's shape, in the words its how-to reads.
struct ScaleHowToTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }

    /// Noon on December 10, 2026.
    private static let today = Date(timeIntervalSince1970: 1_796_904_000)

    private static func step(
        _ key: String, _ type: ScaleType, _ position: ScalePosition
    ) throws
        -> ScaleStep
    {
        ScaleStep(Scale(key: try #require(PitchClass(name: key)), type: type), position)
    }

    private static func lines(of step: ScaleStep, passed: [String: Date] = [:]) -> [String] {
        ScaleHowTo(step: step, passed: passed, today: today, calendar: calendar).lines
    }

    @Test func aPositionSaysItsFirstNoteAndTheFingerThatPlaysIt() throws {
        // Arrange
        let boxOne = try Self.step("A", .minorPentatonic, .number(1))

        // Act
        let lines = Self.lines(of: boxOne)

        // Assert
        #expect(lines.contains("Start on A, fret 5 on the low E string, with your first finger."))
    }

    @Test(arguments: [
        (
            "G", ScaleType.majorPentatonic, 1,
            "G, fret 3 on the low E string, with your second finger; your first finger rests over fret 2."
        ),
        (
            "A", .minorPentatonic, 2,
            "C, fret 8 on the low E string, with your second finger; your first finger rests over fret 7."
        ),
        (
            "G", .mixolydian, 1,
            "G, fret 3 on the low E string, with your second finger; your first finger rests over fret 2."
        ),
    ])
    func aFirstNoteUnderAnotherFingerSaysWhereTheFirstRests(
        key: String, type: ScaleType, position: Int, start: String
    ) throws {
        // Arrange
        let step = try Self.step(key, type, .number(position))

        // Act
        let lines = Self.lines(of: step)

        // Assert: never a fret the scale doesn't play there
        #expect(lines.contains("Start on \(start)"))
    }

    @Test func aShapePassedIsNamedWithItsDay() throws {
        // Arrange: A minor pentatonic's box 2 passed on November 20
        let gMajor = try Self.step("G", .majorPentatonic, .number(1))
        let boxTwo = try Self.step("A", .minorPentatonic, .number(2))
        let november20 = Self.today - 20 * 86_400

        // Act
        let lines = Self.lines(of: gMajor, passed: [boxTwo.id: november20])

        // Assert
        #expect(
            lines.first
                == "Same shape as your A minor pentatonic (box 2), passed Nov 20, 5 frets lower, at frets 2 to 5; home is now G (orange), not A."
        )
    }

    @Test func aShapeAtTheNutSaysWhatTheNutIs() throws {
        // Arrange
        let open = try Self.step("E", .minorPentatonic, .open)
        let boxOne = try Self.step("A", .minorPentatonic, .number(1))

        // Act
        let lines = Self.lines(of: open, passed: [boxOne.id: Self.today - 20 * 86_400])

        // Assert
        #expect(
            lines.first
                == "Same shape as your A minor pentatonic (box 1), passed Nov 20, moved down to the nut (the strip at the end of the neck), which does your first finger's job; home is now E (orange), not A."
        )
    }

    @Test func aPassOnTheDayItIsSaysToday() {
        // Act
        let said = Self.today.dayName(today: Self.today + 3_600, calendar: Self.calendar)

        // Assert
        #expect(said == "today")
    }

    @Test func aPassInAnotherYearSaysWhichYear() {
        // Arrange
        let lastYear = Self.today - 400 * 86_400

        // Act
        let said = lastYear.dayName(today: Self.today, calendar: Self.calendar)

        // Assert
        #expect(said == "Nov 5, 2025")
    }

    @Test(arguments: [
        ("A", ScaleType.dorian, 1, "Play A natural minor's position 1 with F♯ in place of each F."),
        (
            "C", .lydian, 1,
            "Play C major's position 1 with F♯ in place of each F; the higher F♯ is on the B string, fret 7, not the G string's fret 11."
        ),
        (
            "A", .phrygian, 1,
            "Play A natural minor's position 1 with B♭ in place of each B; the middle B♭ is on the D string, fret 8, not the G string's fret 3."
        ),
    ])
    func aModeSaysWhereItsChangedNotesAre(
        key: String, type: ScaleType, position: Int, line: String
    ) throws {
        // Arrange
        let step = try Self.step(key, type, .number(position))

        // Act
        let lines = Self.lines(of: step)

        // Assert: one dot a fret over, unless the note sits on another string
        #expect(lines.first == line)
    }

    @Test func aModeWhoseMajorIsAShapePassedOnAnotherHomeNamesThatShape() throws {
        // Arrange: C major's position 1 passed, which D major's moves up two
        let mixolydian = try Self.step("D", .mixolydian, .number(1))
        let cMajor = try Self.step("C", .major, .number(1))

        // Act
        let lines = Self.lines(of: mixolydian, passed: [cMajor.id: Self.today - 20 * 86_400])

        // Assert
        #expect(
            lines.first
                == "Play your C major (position 1), passed Nov 20, 2 frets higher (D major's position 1), with C in place of each C♯."
        )
    }

    @Test func aModeAnOctaveFromItsMajorMovesAPassedShapeOnce() throws {
        // Arrange: C major's position 3 passed; D♭ Lydian's is played an
        // octave above D♭ major's, 1 fret above C major's
        let lydian = try Self.step("D♭", .lydian, .number(3))
        let cMajor = try Self.step("C", .major, .number(3))

        // Act
        let lines = Self.lines(of: lydian, passed: [cMajor.id: Self.today - 20 * 86_400])

        // Assert: one move from the shape passed, not two
        #expect(
            lines.first?.hasPrefix(
                "Play your C major (position 3), passed Nov 20, 1 fret higher (D♭ major's position 3, an octave higher), with G in place of each G♭"
            ) == true, "\(lines.first ?? "")")
    }

    @Test func aModeBuiltOnAPassedShapeSaysItIsBuiltOnIt() throws {
        // Arrange
        let phrygian = try Self.step("A", .phrygian, .number(1))
        let minor = try Self.step("A", .naturalMinor, .number(1))

        // Act
        let lines = Self.lines(of: phrygian, passed: [minor.id: Self.today - 20 * 86_400])

        // Assert: not the same shape, as one note moves string
        #expect(
            lines.first
                == "Built on your A natural minor (position 1), passed Nov 20, with B♭ in place of each B; the middle B♭ is on the D string, fret 8, not the G string's fret 3."
        )
    }

    @Test func aModeOnASharpHomeNamesItsMinorAsItSpellsHome() throws {
        // Arrange: D♯ Phrygian, whose minor the chooser writes E♭ minor
        let phrygian = try Self.step("D♯", .phrygian, .number(1))

        // Act
        let lines = Self.lines(of: phrygian)

        // Assert
        #expect(
            lines.first?.hasPrefix(
                "Play D♯ natural minor (the same as E♭ natural minor) in position 1 with E in place of each E♯ (played as F)"
            ) == true)
    }

    @Test func aModeOnAPassedMinorWrittenOtherwiseSaysItsNotesAsPlayed() throws {
        // Arrange: E♭ natural minor passed, D♯ Phrygian played
        let phrygian = try Self.step("D♯", .phrygian, .number(1))
        let minor = try Self.step("E♭", .naturalMinor, .number(1))

        // Act
        let lines = Self.lines(of: phrygian, passed: [minor.id: Self.today - 20 * 86_400])

        // Assert: E♭ minor has an F where D♯ Phrygian has E
        #expect(
            lines.first?.hasPrefix(
                "Built on your E♭ natural minor (position 1), passed Nov 20, with E in place of each F"
            )
                == true)
    }

    @Test func aModeAnOctaveFromItsMajorSaysHowFar() throws {
        // Arrange
        let lydian = try Self.step("D♭", .lydian, .number(3))

        // Act
        let lines = Self.lines(of: lydian)

        // Assert
        #expect(
            lines.first?.hasPrefix(
                "Play D♭ major's position 3, 12 frets higher, with G in place of each G♭")
                == true)
    }

    @Test func aNoteWrittenOnAWhiteKeysNeighborSaysWhereItIsPlayed() throws {
        // Arrange
        let dorian = try Self.step("G♯", .dorian, .number(1))

        // Act
        let lines = Self.lines(of: dorian)

        // Assert
        #expect(lines.contains { $0.hasPrefix("Over the drone, listen for E♯ (played as F):") })
    }

    @Test(arguments: [
        ("A", 1, "Built on A minor pentatonic's box 1, with B and F added: the squares."),
        (
            "F", 1,
            "Built on F minor pentatonic's box 1, 12 frets higher, with G and D♭ added: the squares."
        ),
    ])
    func aMinorPositionSaysTheBoxItIsBuiltOn(key: String, position: Int, line: String) throws {
        // Arrange
        let step = try Self.step(key, .naturalMinor, .number(position))

        // Act
        let lines = Self.lines(of: step)

        // Assert
        #expect(lines.first == line)
    }

    @Test func aPositionOnAPassedBoxNamesItAsYours() throws {
        // Arrange
        let minor = try Self.step("A", .naturalMinor, .number(1))
        let box = try Self.step("A", .minorPentatonic, .number(1))

        // Act
        let lines = Self.lines(of: minor, passed: [box.id: Self.today - 20 * 86_400])

        // Assert
        #expect(
            lines.first
                == "Built on your A minor pentatonic (box 1), passed Nov 20, with B and F added: the squares."
        )
    }

    @Test(arguments: [
        (
            "A", ScaleType.dorian, 1,
            [
                "Stretch across five frets on the A string: frets 5, 7 and 9 with fingers 1, 2 and 4.",
                "Move your hand back a fret for the G string: frets 4, 5 and 7 with fingers 1, 2 and 4; then back up for the B string.",
            ]
        ),
        (
            "G", .major, 2,
            [
                "Move your hand back a fret for the D string: frets 4, 5 and 7 with fingers 1, 2 and 4.",
                "Move your hand up a fret for the B string: frets 5, 7 and 8 with fingers 1, 3 and 4.",
            ]
        ),
        (
            "A", .minorPentatonic, 3,
            ["Move your hand up a fret for the B string: frets 10 and 13 with fingers 1 and 4."]
        ),
    ])
    func eachStringTheHandMovesOrStretchesForNamesItsFretsAndFingers(
        key: String, type: ScaleType, position: Int, hand: [String]
    ) throws {
        // Arrange
        let step = try Self.step(key, type, .number(position))

        // Act
        let lines = Self.lines(of: step)

        // Assert: string by string, low to high
        #expect(lines.filter { $0.hasPrefix("Move your hand") || $0.hasPrefix("Stretch") } == hand)
        #expect(!lines.contains { $0.hasPrefix("Your first finger reaches back") })
    }

    @Test func aStringTheHandMovesAndStretchesForSaysBoth() throws {
        // Arrange
        let step = try Self.step("G", .major, .number(4))

        // Act
        let lines = Self.lines(of: step)

        // Assert: the last string, so nothing to move back up for
        #expect(
            lines.contains(
                "Move your hand back a fret for the high E string and stretch across five frets: frets 8, 10 and 12 with fingers 1, 2 and 4."
            ))
    }

    @Test(arguments: [GatePart?.none] + GatePart.allCases.map(Optional.some))
    func theHowToLeavesTheRuleToTheGate(part: GatePart?) throws {
        // Arrange
        let step = try Self.step("A", .naturalMinor, .number(1))

        // Act
        let lines = ScaleHowTo(step: step, part: part, today: Self.today, calendar: Self.calendar)
            .lines

        // Assert: said once, in the gate's rows
        #expect(!lines.contains { $0.hasPrefix("To pass") })
    }

    @Test func theRoutineLeavesEyesClosedToItsPart() throws {
        // Arrange
        let step = try Self.step("A", .naturalMinor, .number(1))

        // Act
        let lines = Self.lines(of: step)

        // Assert
        #expect(lines.last == "Play it once or twice, rest 10 to 20 seconds, repeat.")
    }

    @Test func aMajorPositionNamesItsPentatonicsBoxShape() throws {
        // Arrange
        let step = try Self.step("C", .major, .number(1))

        // Act
        let lines = Self.lines(of: step)

        // Assert
        #expect(
            lines.first
                == "Built on C major pentatonic's position 1, the minor pentatonic's box 2 shape, with F and B added: the squares."
        )
    }
}
