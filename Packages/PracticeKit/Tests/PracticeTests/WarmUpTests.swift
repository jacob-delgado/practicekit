import Foundation
import Practice
import Testing
import Theory

struct WarmUpTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func week(from start: Date) -> [WarmUp] {
        (0..<7).map { WarmUp.exercise(on: start + Double($0) * 86_400, calendar: calendar) }
    }

    @Test func aWeekRotatesThroughEveryKindAndEndsLoose() throws {
        // Arrange: a day that starts the cycle
        let start = try #require(
            (0..<7).map { Date(timeIntervalSince1970: Double($0) * 86_400) }
                .first { WarmUp.exercise(on: $0, calendar: Self.calendar) == .spider })

        // Act
        let week = Self.week(from: start)

        // Assert
        #expect(week[0] == .spider && week[3] == .spider)
        #expect(week[6] == .loosening)
        #expect(week.filter { if case .fingerOrder = $0 { true } else { false } }.count == 2)
        #expect(week.filter { if case .independence = $0 { true } else { false } }.count == 2)
    }

    /// The loosening day is a Wednesday wherever the guitarist lives, as
    /// the scale review on it is named: counted from the first day of
    /// 1970 on their calendar, not from the instant 1970 began in UTC,
    /// which in the Americas falls on the last day of 1969.
    @Test(arguments: ["America/Phoenix", "UTC", "Asia/Tokyo"])
    func looseningFallsOnWednesdayInEveryTimeZone(zone: String) throws {
        // Arrange
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let wednesdayNoon = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 12)))

        // Act
        let exercise = WarmUp.exercise(on: wednesdayNoon, calendar: calendar)

        // Assert
        #expect(exercise == .loosening)
    }

    /// The same on any calendar a Mac can use: in the Buddhist, Japanese or
    /// Hebrew calendar, year 1970 is another time.
    @Test(arguments: [Calendar.Identifier.buddhist, .japanese, .hebrew])
    func looseningFallsOnWednesdayOnEveryCalendar(identifier: Calendar.Identifier) throws {
        // Arrange
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let wednesdayNoon = try #require(
            gregorian.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 12)))
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = gregorian.timeZone

        // Act
        let exercise = WarmUp.exercise(on: wednesdayNoon, calendar: calendar)

        // Assert
        #expect(exercise == .loosening)
    }

    @Test func fingerOrdersAndLiftedFingersMoveOnEachTime() {
        // Arrange
        let days = (0..<28).map { Date(timeIntervalSince1970: Double($0) * 86_400) }

        // Act
        let exercises = days.map { WarmUp.exercise(on: $0, calendar: Self.calendar) }

        // Assert: no order or lifted finger repeats back to back
        let orders = exercises.compactMap {
            if case .fingerOrder(let order) = $0 { order } else { nil }
        }
        let lifted = exercises.compactMap {
            if case .independence(let finger) = $0 { finger } else { nil }
        }
        #expect(orders.count == 8 && Set(orders).count == 8)
        #expect(zip(lifted, lifted.dropFirst()).allSatisfy { $0 != $1 })
        #expect(Set(lifted) == [1, 2, 3, 4])
    }

    @Test func thereAreTwentyFourFingerOrdersStartingPlain() {
        // Act
        let orders = WarmUp.fingerOrders

        // Assert
        #expect(orders.count == 24 && Set(orders).count == 24)
        #expect(orders.first == [1, 2, 3, 4])
    }

    @Test func theSpiderPutsEachFingerOnItsOwnFretOnEveryString() {
        // Act
        let notes = WarmUp.spider.notes

        // Assert
        #expect(notes.count == 24)
        #expect(notes.allSatisfy { $0.fret == 4 + ($0.finger ?? 0) })
        #expect(notes.first == FretNote(string: 6, fret: 5, finger: 1))
    }

    @Test func aFingerOrderIsPlayedInThatOrder() {
        // Act
        let notes = WarmUp.fingerOrder([1, 3, 2, 4]).notes

        // Assert
        #expect(notes.prefix(4).map(\.finger) == [1, 3, 2, 4])
        #expect(WarmUp.fingerOrder([1, 3, 2, 4]).title == "Finger order 1-3-2-4")
    }

    @Test(arguments: 1...4)
    func independenceDrawsTheFingerItLiftsApart(finger: Int) {
        // Arrange
        let exercise = WarmUp.independence(lifting: finger)

        // Act
        let lifted = exercise.lifted

        // Assert: the one lifted, on its fret of the G string, among the four
        #expect(lifted == FretNote(string: 3, fret: 4 + finger, finger: finger))
        #expect(exercise.notes.count == 4)
    }

    @Test(arguments: [WarmUp.spider, .fingerOrder([1, 3, 2, 4]), .loosening])
    func anotherWarmUpLiftsNoFinger(_ exercise: WarmUp) {
        // Act & Assert
        #expect(exercise.lifted == nil)
    }

    @Test func looseningHasNothingToFretButSaysWhatToDo() {
        // Act & Assert
        #expect(WarmUp.loosening.notes.isEmpty)
        #expect(!WarmUp.loosening.instructions.isEmpty)
    }

    @Test(arguments: [
        (
            WarmUp.spider,
            "Not a speed test: two notes per click at 60 BPM, even and relaxed."
        ),
        (
            WarmUp.fingerOrder([1, 3, 2, 4]),
            "Not a speed test: two notes per click at 60 BPM, even and relaxed."
        ),
        (
            WarmUp.independence(lifting: 2),
            "Not a speed test: lift on one click and put it back on the next, at 60 BPM."
        ),
        (WarmUp.loosening, "No click today: loosen up and check for tension."),
    ])
    func eachSaysItsOwnPace(exercise: WarmUp, pace: String) {
        // Act & Assert
        #expect(exercise.pace == pace)
    }

    @Test func aFingerOrderNamesTheFretsItPlays() {
        // Act
        let instructions = WarmUp.fingerOrder([1, 3, 2, 4]).instructions

        // Assert
        #expect(
            instructions.first
                == "Play frets 5, 7, 6, 8 (fingers 1-3-2-4) on each string, from the low E string to the high E and back."
        )
    }

    /// A ring finger that won't lift is the hand, not the student doing it
    /// wrong: said on its own day, where it is the one lifted.
    @Test(arguments: [
        (1, "A small lift is enough; don't force it."),
        (
            3,
            "Finger 3, the ring finger, is the hardest to lift: a small lift is enough; don't force it."
        ),
    ])
    func liftingFingersSaysASmallLiftIsEnough(finger: Int, ending: String) {
        // Act
        let instructions = WarmUp.independence(lifting: finger).instructions

        // Assert
        #expect(instructions.last?.hasSuffix(ending) == true)
        #expect(instructions.last?.contains("ring finger") == (finger == 3))
    }

    /// Every exercise the rotation deals, and one the id can't name.
    static let exercises: [WarmUp] =
        [.spider, .loosening] + WarmUp.fingerOrders.map(WarmUp.fingerOrder)
        + (1...4).map(WarmUp.independence)

    @Test(arguments: exercises)
    func anExerciseIsNamedByItsID(_ exercise: WarmUp) {
        // Act
        let read = WarmUp(id: exercise.id)

        // Assert
        #expect(read == exercise)
    }

    @Test(arguments: ["", "spider-1", "fingerOrder-1-2-3", "fingerOrder-1-1-2-3", "independence-5"])
    func anIDThatNamesNoExerciseReadsAsNone(id: String) {
        // Act & Assert
        #expect(WarmUp(id: id) == nil)
    }
}
