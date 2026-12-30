import Foundation
import Practice
import Testing

/// Where a pass leaves the tempo (docs/design.md, *The method*: tempo up
/// after 5 clean in a row on 2 separate days).
struct TempoLadderTests {
    private typealias Ladder = PracticeProgress.TempoLadder

    /// Gregorian, in UTC and US English, so a day's name reads the same
    /// wherever the tests run.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    /// Wednesday, December 9, 2026: the session's day.
    private static let today = date(2026, 12, 9)

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    /// `bpm` held `daysAgo` days before today.
    private static func held(_ bpm: Int, daysAgo: Int) -> Ladder.Day {
        Ladder.Day(
            day: calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today, bpm: bpm)
    }

    private static func ladder(
        passed: Int, earlier: [Ladder.Day] = [], fullSpeed: Int?,
        rules: PracticeRules = PracticeRules()
    ) -> Ladder {
        Ladder(
            passedBPM: passed, earlierDays: earlier, fullSpeedBPM: fullSpeed, today: today,
            calendar: calendar, rules: rules)
    }

    @Test func aFirstDaysPassIsNotLuckTodayAndIsPlayedAgainOnAnotherDay() {
        // Act
        let ladder = Self.ladder(passed: 80, fullSpeed: 92)

        // Assert
        #expect(ladder.next == .again)
        #expect(
            ladder.meaning
                == "That wasn't luck: 5 in a row at 80\u{A0}BPM. Pass 80 on another day and it goes up."
        )
        #expect(ladder.nextTime == "Next time: 80\u{A0}BPM again.")
    }

    @Test func aPassOnASecondDayNamesTheDayThatStepsTheTempoUp() {
        // Act: also passed at 80 on Monday
        let ladder = Self.ladder(
            passed: 80, earlier: [Self.held(75, daysAgo: 4), Self.held(80, daysAgo: 2)],
            fullSpeed: 92)

        // Assert
        #expect(ladder.next == .up(toBPM: 85))
        #expect(ladder.meaning == "That wasn't luck: 5 in a row at 80\u{A0}BPM.")
        #expect(ladder.nextTime == "You also passed 80 on Monday, so next time: 85\u{A0}BPM.")
    }

    @Test(arguments: [
        (daysAgo: 1, said: "yesterday"),
        (daysAgo: 6, said: "on Thursday"),
        (daysAgo: 7, said: "on December 2"),
        (daysAgo: 40, said: "on October 30"),
    ])
    func theEarlierDayIsNamedAsItIsSaid(daysAgo: Int, said: String) {
        // Act
        let ladder = Self.ladder(
            passed: 80, earlier: [Self.held(80, daysAgo: daysAgo)], fullSpeed: 92)

        // Assert
        #expect(ladder.nextTime == "You also passed 80 \(said), so next time: 85\u{A0}BPM.")
    }

    @Test func theLatestEarlierPassIsTheOneNamed() {
        // Act: passed at 80 or faster on Saturday and Monday
        let ladder = Self.ladder(
            passed: 80, earlier: [Self.held(82, daysAgo: 4), Self.held(80, daysAgo: 2)],
            fullSpeed: 92)

        // Assert
        #expect(ladder.nextTime == "You also passed 80 on Monday, so next time: 85\u{A0}BPM.")
    }

    @Test(arguments: [(earlier: 85, steps: true), (earlier: 75, steps: false)])
    func anEarlierDayCountsWhenItPassedThisTempoOrFaster(earlier: Int, steps: Bool) {
        // Act
        let ladder = Self.ladder(
            passed: 80, earlier: [Self.held(earlier, daysAgo: 1)], fullSpeed: 92)

        // Assert
        #expect(ladder.next == (steps ? .up(toBPM: 85) : .again))
    }

    @Test func aDayThatStartedLowerGoesBackToWhereItWasLeftOff() {
        // Act: 89 held yesterday, today's pass at 80, whose step up is 85
        let ladder = Self.ladder(passed: 80, earlier: [Self.held(89, daysAgo: 1)], fullSpeed: 92)

        // Assert
        #expect(ladder.next == .backTo(bpm: 89))
        #expect(ladder.nextTime == "Next time: back to 89\u{A0}BPM, where you left off.")
        #expect(
            ladder.restOfStep
                == "Try a few at 89 (misses are fine), loop the hardest bars, then end with one clean at 80."
        )
    }

    @Test func aTempoHeldLongerAgoThanTheRecentDaysIsNotWhereItWasLeftOff() {
        // Act: 89 held 90 days ago, the day before the recent days; today's
        // pass at 80, whose step up is 85
        let ladder = Self.ladder(passed: 80, earlier: [Self.held(89, daysAgo: 90)], fullSpeed: 92)

        // Assert: not sent back to a tempo that long ago; its day still
        // counts as a pass at 80, so the tempo steps up
        #expect(ladder.next == .up(toBPM: 85))
    }

    @Test func theStepUpStopsAtFullSpeed() {
        // Act
        let ladder = Self.ladder(passed: 90, earlier: [Self.held(90, daysAgo: 1)], fullSpeed: 92)

        // Assert
        #expect(ladder.next == .up(toBPM: 92))
        #expect(
            ladder.nextTime
                == "You also passed 90 yesterday, so next time: full speed (92\u{A0}BPM).")
    }

    @Test(arguments: [92, 96])
    func atFullSpeedTheLadderIsClimbed(passed: Int) {
        // Act
        let ladder = Self.ladder(passed: passed, fullSpeed: 92)

        // Assert
        #expect(ladder.next == .fullSpeed)
        #expect(ladder.meaning == "That wasn't luck: 5 in a row at full speed.")
        #expect(ladder.nextTime == "Next time: full speed (92\u{A0}BPM) again.")
    }

    @Test func withoutAFullSpeedTheTempoStepsUpWithoutEnd() {
        // Act
        let ladder = Self.ladder(
            passed: 200, earlier: [Self.held(200, daysAgo: 1)], fullSpeed: nil)

        // Assert
        #expect(ladder.next == .up(toBPM: 205))
    }

    @Test func aStepUpIsAShareOfTheSongsFullSpeed() {
        // Arrange: 5 BPM a step at 100 BPM is 10 on a song of 200
        let fullSpeed = 200

        // Act
        let ladder = Self.ladder(
            passed: 140, earlier: [Self.held(140, daysAgo: 1)], fullSpeed: fullSpeed)

        // Assert
        #expect(ladder.next == .up(toBPM: 150))
    }

    @Test func theDaysAndTheStepAreTheRules() {
        // Arrange: 3 days to step up, 10 BPM a step
        var rules = PracticeRules()
        rules.daysToTempoUp = 3
        rules.tempoUp = 10

        // Act
        let twoDays = Self.ladder(
            passed: 80, earlier: [Self.held(80, daysAgo: 1)], fullSpeed: 100, rules: rules)
        let threeDays = Self.ladder(
            passed: 80, earlier: [Self.held(80, daysAgo: 3), Self.held(82, daysAgo: 1)],
            fullSpeed: 100, rules: rules)

        // Assert
        #expect(twoDays.next == .again)
        #expect(threeDays.next == .up(toBPM: 90))
    }

    @Test func daysStillToPassAreCounted() {
        // Arrange: 3 days to step up
        var rules = PracticeRules()
        rules.daysToTempoUp = 3

        // Act
        let ladder = Self.ladder(passed: 80, fullSpeed: 100, rules: rules)

        // Assert
        #expect(
            ladder.meaning
                == "That wasn't luck: 5 in a row at 80\u{A0}BPM. Pass 80 on 2 more days and it goes up."
        )
    }

    @Test func everyEarlierDayTheStepNeededIsNamed() {
        // Arrange: 3 days to step up
        var rules = PracticeRules()
        rules.daysToTempoUp = 3

        // Act
        let ladder = Self.ladder(
            passed: 80, earlier: [Self.held(80, daysAgo: 4), Self.held(80, daysAgo: 1)],
            fullSpeed: 100, rules: rules)

        // Assert
        #expect(
            ladder.nextTime
                == "You also passed 80 on Saturday and yesterday, so next time: 85\u{A0}BPM.")
    }

    @Test func aStepUpEachDayNamesNoEarlierDay() {
        // Arrange: a tempo up after a single day's pass
        var rules = PracticeRules()
        rules.daysToTempoUp = 1

        // Act
        let ladder = Self.ladder(passed: 80, fullSpeed: 100, rules: rules)

        // Assert
        #expect(ladder.nextTime == "Next time: 85\u{A0}BPM.")
    }

    @Test(arguments: [nil, 1])
    func belowFullSpeedTheRestOfTheStepTriesTheStepUp(earlierPassDaysAgo: Int?) {
        // Arrange: a first day's pass, or a second's
        let earlier = earlierPassDaysAgo.map { [Self.held(80, daysAgo: $0)] } ?? []

        // Act
        let ladder = Self.ladder(passed: 80, earlier: earlier, fullSpeed: 92)

        // Assert
        #expect(
            ladder.restOfStep
                == "Try a few at 85 (misses are fine), loop the hardest bars, then end with one clean at 80."
        )
    }

    @Test func nearFullSpeedTheRestOfTheStepTriesFullSpeed() {
        // Act
        let ladder = Self.ladder(passed: 90, fullSpeed: 92)

        // Assert
        #expect(
            ladder.restOfStep
                == "Try a few at 92 (misses are fine), loop the hardest bars, then end with one clean at 90."
        )
    }

    @Test func atFullSpeedTheRestOfTheStepKeepsIt() {
        // Act
        let ladder = Self.ladder(passed: 92, fullSpeed: 92)

        // Assert
        #expect(
            ladder.restOfStep == "Loop the hardest bars, then end with one clean at full speed.")
    }

    @Test func aPassedPartLyingInAnotherEndsItsStepPlayingTheOneAround() {
        // Arrange
        let ladder = Self.ladder(passed: 80, fullSpeed: 92)

        // Act
        let rest = ladder.restOfStep(steppingOut: "all of Chorus")

        // Assert
        #expect(
            rest
                == "Try a few at 85 (misses are fine), loop the hardest bars, then play all of Chorus once at 80."
        )
    }
}
