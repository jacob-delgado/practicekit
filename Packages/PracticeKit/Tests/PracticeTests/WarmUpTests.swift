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
}
