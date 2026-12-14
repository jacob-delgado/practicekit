import Practice
import Testing

/// How the day is planned: its length, and which of a long day's sittings
/// the plan is for, with the second kept for the person's return.
struct DayPlanTests {
    /// Two hours: past an hour and a half, so two sittings of an hour.
    private static let longDay = PlannedLength.other(120)

    /// A day of `length` chosen, for its first sitting.
    private static func chosen(_ length: PlannedLength) -> DayPlan {
        var day = DayPlan()
        _ = day.choose(length)
        return day
    }

    /// A long day whose first sitting has started.
    private static func secondSitting() -> DayPlan {
        var day = chosen(longDay)
        _ = day.sessionStarted()
        return day
    }

    /// A long day planned as one sitting.
    private static func wholeDay() -> DayPlan {
        var day = chosen(longDay)
        day.plan(as: .one)
        return day
    }

    @Test func aLengthChosenPlansTheDaysFirstSitting() {
        // Arrange
        var day = DayPlan()

        // Act
        let kept = day.choose(.preset(45))

        // Assert
        #expect(kept == nil)
        #expect(day == Self.chosen(.preset(45)))
    }

    @Test func aLongDayIsTwoSittingsUntilPlannedAsOne() {
        // Arrange
        var day = DayPlan()
        _ = day.choose(Self.longDay)
        let before = day.daySittings

        // Act
        day.plan(as: .one)

        // Assert
        #expect(before == .two)
        #expect(day.daySittings == .one)
        #expect(day.sitting == .whole)
    }

    @Test func aDayThatFitsInOneSittingIsntSplit() {
        // Arrange
        var day = Self.chosen(.preset(60))

        // Act
        day.plan(as: .one)

        // Assert
        #expect(day.daySittings == nil)
        #expect(day.sitting == .first)
    }

    @Test func aLongDayInOneSittingIsSplitAgainAtAnotherLength() {
        // Arrange
        var day = Self.wholeDay()

        // Act
        let kept = day.choose(.other(150))

        // Assert
        #expect(kept == nil)
        #expect(day.sitting == .first)
        #expect(day.daySittings == .two)
    }

    @Test func startingTheFirstOfTwoSittingsKeepsTheSecond() {
        // Arrange
        var day = Self.chosen(Self.longDay)

        // Act
        let kept = day.sessionStarted()

        // Assert
        #expect(kept == .keep(dayMinutes: 120))
        #expect(day == Self.secondSitting())
        #expect(day.sitting == .second(ofDay: 120))
        #expect(day.daySittings == nil)
    }

    @Test(arguments: [secondSitting(), wholeDay()])
    func startingTheDaysLastSittingLeavesItToChooseAfresh(_ before: DayPlan) {
        // Arrange
        var day = before

        // Act
        let kept = day.sessionStarted()

        // Assert
        #expect(kept == .forget)
        #expect(day == DayPlan())
    }

    @Test func startingADayInOneSittingPlansItAgain() {
        // Arrange
        var day = Self.chosen(.preset(30))

        // Act
        let kept = day.sessionStarted()

        // Assert
        #expect(kept == nil)
        #expect(day == Self.chosen(.preset(30)))
    }

    @Test func aSessionStartedWithNoLengthChangesNothing() {
        // Arrange
        var day = DayPlan()

        // Act
        let kept = day.sessionStarted()

        // Assert
        #expect(kept == nil)
        #expect(day == DayPlan())
    }

    @Test func anotherLengthOnTheSecondSittingPlansTheDayAfresh() {
        // Arrange
        var day = Self.secondSitting()

        // Act
        let kept = day.choose(.preset(45))

        // Assert
        #expect(kept == .forget)
        #expect(day == Self.chosen(.preset(45)))
    }

    @Test(arguments: [PlannedLength.unchosen, longDay])
    func noLengthOrTheSameKeepsTheSecondSitting(_ length: PlannedLength) {
        // Arrange
        var day = Self.secondSitting()

        // Act
        let kept = day.choose(length)

        // Assert
        #expect(kept == nil)
        #expect(day.sitting == .second(ofDay: 120))
    }

    @Test func aFalseStartAfterTheFirstSittingLeavesNoSecondWaiting() {
        // Arrange
        var day = Self.secondSitting()

        // Act
        let kept = day.falseStart()

        // Assert
        #expect(kept == .forget)
        #expect(day == Self.chosen(Self.longDay))
    }

    @Test func aFalseStartOfADaysFirstSittingKeepsNothingToForget() {
        // Arrange
        var day = Self.chosen(.preset(30))

        // Act
        let kept = day.falseStart()

        // Assert
        #expect(kept == nil)
        #expect(day == Self.chosen(.preset(30)))
    }

    @Test func aSecondSittingKeptIsTakenUpWithItsLength() {
        // Arrange: Today opened afresh, nothing chosen
        var day = DayPlan()

        // Act
        day.restore(secondOfDay: 120)

        // Assert
        #expect(day == Self.secondSitting())
    }

    @Test func withNoSecondSittingKeptTheSecondIsTheFirstAgain() {
        // Arrange: kept for yesterday, gone today
        var day = Self.secondSitting()

        // Act
        day.restore(secondOfDay: nil)

        // Assert
        #expect(day == Self.chosen(Self.longDay))
    }
}
