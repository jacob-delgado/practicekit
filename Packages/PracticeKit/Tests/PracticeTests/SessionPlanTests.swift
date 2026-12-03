import Practice
import Testing

struct SessionPlanTests {
    @Test(arguments: [5, 10, 15, 20, 30, 45, 60])
    func everyPlanAddsUpToTheChosenMinutes(minutes: Int) {
        // Act
        let plan = SessionPlan.make(minutes: minutes)

        // Assert
        #expect(plan.reduce(0) { $0 + $1.minutes } == minutes)
    }

    @Test func fiveMinutesIsOneItem() {
        // Act
        let plan = SessionPlan.make(minutes: 5)

        // Assert
        #expect(plan == [PlannedStep(.oneItem, minutes: 5)])
    }

    @Test func tenMinutesFollowsTheShortTemplate() {
        // Act
        let plan = SessionPlan.make(minutes: 10)

        // Assert
        #expect(plan.map(\.kind) == [.tune, .hearIt, .warmUp, .song, .eyesClosed])
        #expect(plan.map(\.minutes) == [1, 1, 2, 5, 1])
    }

    @Test func twentyFiveMinutesHasEveryKindOfStepButABreak() {
        // Act
        let plan = SessionPlan.make(minutes: 25)

        // Assert
        #expect(
            plan.map(\.kind) == [
                .tune, .hearIt, .warmUp, .scale, .song, .chordChanges, .review, .eyesClosed,
            ])
        #expect(plan.map(\.minutes) == [2, 1, 3, 3, 6, 4, 4, 2])
    }

    @Test func overThirtyMinutesTakesABreakAfterTheFirstFifteen() throws {
        // Act
        let plan = SessionPlan.make(minutes: 45)

        // Assert
        let rest = try #require(plan.firstIndex { $0.kind == .rest })
        #expect(plan.prefix(rest).reduce(0) { $0 + $1.minutes } == 15)
        #expect(plan[rest].minutes == 5)
        #expect(plan.suffix(4).map(\.kind) == [.chordChanges, .song, .review, .eyesClosed])
    }

    @Test func noMinutesIsNoPlan() {
        // Act
        let plan = SessionPlan.make(minutes: 0)

        // Assert
        #expect(plan.isEmpty)
    }

    @Test func withoutBreaksALongSessionIsOneStretch() {
        // Arrange
        var rules = PracticeRules()
        rules.takesBreaks = false

        // Act
        let plan = SessionPlan.make(minutes: 45, rules: rules)

        // Assert
        #expect(!plan.contains { $0.kind == .rest })
        #expect(plan.reduce(0) { $0 + $1.minutes } == 45)
    }
}
