import Practice
import Testing

struct PlannedLengthTests {
    @Test func nothingIsChosenAtFirst() {
        // Arrange
        let length = PlannedLength.unchosen

        // Act
        let minutes = length.minutes

        // Assert
        #expect(minutes == nil)
        #expect(!length.isOther)
    }

    @Test func otherStartsFromTheLengthAlreadyChosen() {
        // Arrange
        var length = PlannedLength.preset(45)

        // Act
        length.chooseOther()

        // Assert
        #expect(length == .other(45))
    }

    @Test func otherWithNothingChosenStartsAt25Minutes() {
        // Arrange
        var length = PlannedLength.unchosen

        // Act
        length.chooseOther()

        // Assert
        #expect(length == .other(25))
    }

    @Test(arguments: [(0, 5), (4, 5), (90, 90), (500, 180)])
    func otherMinutesStayInRange(asked: Int, kept: Int) {
        // Arrange
        var length = PlannedLength.unchosen

        // Act
        length.setOther(asked)

        // Assert
        #expect(length.minutes == kept)
    }
}

/// A day past an hour and a half is two sittings; the second is planned
/// once the first starts, and the day's plan is done when it starts.
struct SittingTests {
    @Test func aLongDaysFirstSittingPlansTheLongerHalf() {
        // Arrange
        let sitting = Sitting.first

        // Act
        let minutes = sitting.plannedMinutes(ofDay: 91)

        // Assert
        #expect(minutes == 46)
    }

    @Test func startingTheFirstOfTwoSittingsLeavesTheSecond() throws {
        // Arrange
        let sitting = Sitting.first

        // Act
        let next = try #require(sitting.afterStarting(dayOf: 91))

        // Assert
        #expect(next == .second(ofDay: 91))
        #expect(next.plannedMinutes(ofDay: 91) == 45)
    }

    @Test func startingTheSecondSittingEndsTheDaysPlan() {
        // Arrange
        let sitting = Sitting.second(ofDay: 91)

        // Act
        let next = sitting.afterStarting(dayOf: 91)

        // Assert
        #expect(next == nil)
    }

    @Test(arguments: [5, 30, 90])
    func aDayInOneSittingPlansItAgainAfterStarting(minutes: Int) {
        // Arrange
        let sitting = Sitting.first

        // Act
        let next = sitting.afterStarting(dayOf: minutes)

        // Assert
        #expect(next == .first)
        #expect(Sitting.first.plannedMinutes(ofDay: minutes) == minutes)
    }

    @Test func aLongDayPlannedAsOneSittingPlansAllOfIt() {
        // Arrange
        let sitting = Sitting.whole

        // Act
        let minutes = sitting.plannedMinutes(ofDay: 120)

        // Assert
        #expect(minutes == 120)
    }

    @Test func startingALongDayInOneSittingEndsTheDaysPlan() {
        // Arrange
        let sitting = Sitting.whole

        // Act
        let next = sitting.afterStarting(dayOf: 120)

        // Assert: no second sitting waits
        #expect(next == nil)
    }
}
