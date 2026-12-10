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
                == "Same shape as your A minor pentatonic (box 2), passed Nov 20, 5 frets lower.")
    }

    @Test func aPassOnTheDayItIsSaysToday() {
        // Act
        let said = Self.today.dayName(today: Self.today + 3_600, calendar: Self.calendar)

        // Assert
        #expect(said == "today")
    }
}
