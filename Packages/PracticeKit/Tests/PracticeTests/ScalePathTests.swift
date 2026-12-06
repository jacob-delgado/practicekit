import Foundation
import Practice
import Testing
import Theory

struct ScalePathTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// The first day-7 (loosening) day on or after the epoch, and a day that is not.
    private static func days() throws -> (review: Date, other: Date) {
        let dates = (0..<7).map { Date(timeIntervalSince1970: Double($0) * 86_400) }
        let review = try #require(
            dates.first { WarmUp.exercise(on: $0, calendar: calendar) == .loosening })
        return (review, review + 86_400)
    }

    @Test func theFirstScaleIsTheAMinorPentatonicBox() throws {
        // Act
        let first = try #require(ScalePath.current(passed: []))

        // Assert
        #expect(first.title == "A minor pentatonic, position 1")
        #expect(first.id == "9-minorPentatonic-1")
    }

    @Test func aPassedScaleMovesThePathOn() throws {
        // Arrange
        let first = try #require(ScalePath.beginner.first)

        // Act
        let next = ScalePath.current(passed: [first.id])

        // Assert
        #expect(next == ScalePath.beginner[1])
        #expect(next?.title == "E minor pentatonic, open position")
    }

    @Test func thePathEndsWhenEveryScaleIsPassed() {
        // Act & Assert
        #expect(ScalePath.current(passed: Set(ScalePath.beginner.map(\.id))) == nil)
    }

    @Test func eachModeFollowsTheScaleOnItsHomeInTheSameShape() throws {
        // Act
        let path = ScalePath.beginner
        let modes = path.enumerated().filter { $0.element.scale.type.mode != nil }

        // Assert: after the pentatonic boxes, most played first, each once
        // its home's major or minor is known in that shape
        #expect(modes.map(\.element.scale.type) == [.mixolydian, .dorian, .lydian, .phrygian])
        let lastBox = try #require(path.lastIndex { $0.scale.type == .minorPentatonic })
        for (index, step) in modes {
            let yardstick: ScaleType =
                step.scale.type.mode?.isMajor == true ? .major : .naturalMinor
            let known = path[..<index].contains {
                $0.scale == Scale(key: step.scale.key, type: yardstick)
                    && $0.position == step.position
            }
            #expect(index > lastBox && known, "\(step.title)")
        }
    }

    @Test func everyScaleOnThePathIsDifferent() {
        // Act & Assert
        #expect(Set(ScalePath.beginner.map(\.id)).count == ScalePath.beginner.count)
    }

    @Test func reviewComesOnDaySevenWithTheScaleSeenLongestAgo() throws {
        // Arrange
        let (reviewDay, otherDay) = try Self.days()
        let path = ScalePath.beginner
        let lastSeen = [path[0].id: reviewDay - 3 * 86_400, path[1].id: reviewDay - 20 * 86_400]

        // Act
        let review = ScalePath.review(lastSeen: lastSeen, on: reviewDay, calendar: Self.calendar)
        let notToday = ScalePath.review(lastSeen: lastSeen, on: otherDay, calendar: Self.calendar)

        // Assert
        #expect(review == path[1])
        #expect(notToday == nil)
    }

    @Test func onDaySevenTheDayIsAReviewAndOtherwiseTheNextToLearn() throws {
        // Arrange: the first scale passed
        let (reviewDay, otherDay) = try Self.days()
        let path = ScalePath.beginner
        let lastSeen = [path[0].id: reviewDay - 3 * 86_400]

        // Act
        let review = ScalePath.forDay(lastSeen: lastSeen, on: reviewDay, calendar: Self.calendar)
        let learn = ScalePath.forDay(lastSeen: lastSeen, on: otherDay, calendar: Self.calendar)

        // Assert
        #expect(review == .review(path[0]))
        #expect(learn == .learn(path[1]))
    }

    @Test func nothingPassedMeansNothingToReview() throws {
        // Arrange
        let (reviewDay, _) = try Self.days()

        // Act & Assert
        #expect(ScalePath.review(lastSeen: [:], on: reviewDay, calendar: Self.calendar) == nil)
    }

    @Test func theGateHasThreePartsAtItsTempos() {
        // Act & Assert
        #expect(GatePart.allCases.map(\.tempoBPM) == [80, 60, nil])
        #expect(GatePart.names.count == 3)
    }
}
