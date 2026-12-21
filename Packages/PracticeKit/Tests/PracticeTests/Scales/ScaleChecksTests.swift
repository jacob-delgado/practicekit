import Foundation
import Practice
import Testing
import Theory

/// A passed scale played once from memory: on the 1st, 3rd, 7th and 21st
/// day after it passes, again 2 days after a miss, then in the weekly turn;
/// two misses in a row put it back on the path.
struct ScaleChecksTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// 9 in the morning of the day a scale passes.
    private static let passed = Date(timeIntervalSince1970: 20_787 * 86_400 + 9 * 3_600)
    private static let aMinor = ScalePath.beginner[0]

    /// `days` days after the pass, at the same time of day.
    private static func day(_ days: Int) -> Date {
        passed + Double(days) * 86_400
    }

    /// `step`, passed on day `passedOn`, with cold runs on the days given.
    private static func history(
        _ step: ScaleStep = aMinor, passedOn: Int? = 0, coldRuns: [(day: Int, clean: Bool)] = [],
        reviewedOn: Int? = nil
    ) -> ScaleHistory {
        ScaleHistory(
            scaleID: step.id, passedAt: passedOn.map(day), reviewedAt: reviewedOn.map(day),
            coldRuns: coldRuns.map { ScaleHistory.ColdRun(at: day($0.day), isClean: $0.clean) })
    }

    private static func check(_ histories: [ScaleHistory], onDay days: Int) -> ScaleStep? {
        ScalePath.check(histories, on: day(days), calendar: calendar)
    }

    @Test func theMethodChecksOnTheFirstThirdSeventhAndTwentyFirstDaysAndTwoDaysAfterAMiss() {
        // Act
        let rules = PracticeRules()

        // Assert
        #expect(rules.scaleCheckDays == [1, 3, 7, 21])
        #expect(rules.daysToCheckAgainAfterMiss == 2)
        #expect(rules.missesToRelearn == 2)
    }

    @Test(arguments: [
        (1, true), (2, false), (3, true), (4, false), (6, false), (7, true), (8, false),
        (20, false), (21, true),
    ])
    func playedCleanOnTimeAScaleIsCheckedOnItsCheckDays(day: Int, isDue: Bool) {
        // Arrange: each check before `day` played clean on its day
        let played = [1, 3, 7, 21].filter { $0 < day }.map { (day: $0, clean: true) }
        let history = Self.history(coldRuns: played)

        // Act
        let check = Self.check([history], onDay: day)

        // Assert
        #expect(check == (isDue ? Self.aMinor : nil))
    }

    @Test(arguments: [1, 2])
    func aCheckNotPlayedOnItsDayIsDueUntilTheNextChecksDay(day: Int) {
        // Arrange: no step on day 1
        let history = Self.history()

        // Act
        let check = Self.check([history], onDay: day)

        // Assert
        #expect(check == Self.aMinor)
    }

    @Test func aLateCheckLeavesTheNextOnItsOwnDay() {
        // Arrange: the first check played on day 2
        let history = Self.history(coldRuns: [(day: 2, clean: true)])

        // Act
        let dayTwo = Self.check([history], onDay: 2)
        let dayThree = Self.check([history], onDay: 3)

        // Assert
        #expect(dayTwo == nil)
        #expect(dayThree == Self.aMinor)
    }

    @Test(arguments: [22, 23, 30])
    func aScalePastItsCheckDaysIsInTheWeeklyTurnWithoutBeingChecked(day: Int) {
        // Arrange: passed before checks were kept, so none were played
        let history = Self.history()

        // Act
        let check = Self.check([history], onDay: day)
        let inTurn = history.isInWeeklyTurn(on: Self.day(day), calendar: Self.calendar)

        // Assert
        #expect(check == nil)
        #expect(inTurn)
    }

    @Test(arguments: [0, 1, 6, 7, 20, 21])
    func aScaleInItsCheckDaysIsNotInTheWeeklyTurn(day: Int) {
        // Act
        let inTurn = Self.history().isInWeeklyTurn(on: Self.day(day), calendar: Self.calendar)

        // Assert
        #expect(!inTurn)
    }

    @Test(arguments: [(31, false), (32, true), (35, true)])
    func aMissIsPlayedFromMemoryAgainTwoDaysLater(day: Int, isDue: Bool) {
        // Arrange: in the weekly turn, missed on its review on day 30
        let history = Self.history(coldRuns: [(day: 30, clean: false)], reviewedOn: 30)

        // Act
        let check = Self.check([history], onDay: day)
        let inTurn = history.isInWeeklyTurn(on: Self.day(day), calendar: Self.calendar)

        // Assert
        #expect(check == (isDue ? Self.aMinor : nil))
        #expect(!inTurn)
    }

    @Test func aCleanRunAfterAMissPutsItBackInTheWeeklyTurn() {
        // Arrange
        let history = Self.history(
            coldRuns: [(day: 30, clean: false), (day: 32, clean: true)], reviewedOn: 32)

        // Act
        let check = Self.check([history], onDay: 33)
        let inTurn = history.isInWeeklyTurn(on: Self.day(33), calendar: Self.calendar)

        // Assert
        #expect(check == nil)
        #expect(inTurn)
    }

    @Test func aCheckMissedIsPlayedAgainBeforeTheNextCheck() {
        // Arrange: the first check missed
        let history = Self.history(coldRuns: [(day: 1, clean: false)])

        // Act
        let dayTwo = Self.check([history], onDay: 2)
        let dayThree = Self.check([history], onDay: 3)

        // Assert
        #expect(dayTwo == nil)
        #expect(dayThree == Self.aMinor)
    }

    @Test(arguments: [(false, true), (true, false)])
    func aSecondMissInARowPutsTheScaleBackOnThePath(lastWasClean: Bool, slips: Bool) {
        // Arrange
        let history = Self.history(coldRuns: [(day: 1, clean: lastWasClean)])

        // Act & Assert
        #expect(history.slipsWithAMiss() == slips)
    }

    @Test func aMissBeforeTheScalePassedAgainDoesNotCount() {
        // Arrange: missed twice, passed again on day 5
        let history = Self.history(
            passedOn: 5, coldRuns: [(day: 1, clean: false), (day: 3, clean: false)])

        // Act & Assert
        #expect(!history.slipsWithAMiss())
        #expect(Self.check([history], onDay: 6) == Self.aMinor)
    }

    @Test func whenSeveralAreDueTheOneDueLongestComesFirst() {
        // Arrange: the path's second scale missed on day 9, the first
        // passed on day 11
        let second = ScalePath.beginner[1]
        let histories = [
            Self.history(passedOn: 11),
            Self.history(second, passedOn: -30, coldRuns: [(day: 9, clean: false)]),
        ]

        // Act
        let check = Self.check(histories, onDay: 12)

        // Assert: the miss, due since day 11, before the first's check, due
        // from day 12
        #expect(check == second)
    }

    @Test func aScaleNotPassedIsNeverChecked() {
        // Arrange
        let history = Self.history(passedOn: nil)

        // Act & Assert
        #expect(Self.check([history], onDay: 1) == nil)
    }

    @Test func aReviewPlaysTheGatesFirstPartAtEightyBPM() {
        // Arrange
        let mode = ScaleStep(Scale(key: PitchClass(7), type: .mixolydian), .open)

        // Act
        let parts = (scale: Self.aMinor.reviewPart, mode: mode.reviewPart)

        // Assert
        #expect(parts == (scale: .oneNotePerClick, mode: .shape))
        #expect(parts.scale.tempoBPM == 80)
        #expect(parts.mode.tempoBPM == 80)
    }

    /// A scale an earlier version offered, as its saved id names it.
    private static func noLongerAScale(
        passedOn: Int?, coldRuns: [(day: Int, clean: Bool)] = []
    )
        -> ScaleHistory
    {
        ScaleHistory(
            scaleID: "0-major-6", passedAt: passedOn.map(day), reviewedAt: nil,
            coldRuns: coldRuns.map { ScaleHistory.ColdRun(at: day($0.day), isClean: $0.clean) })
    }

    @Test func aScaleNoLongerOfferedIsNeverTheOneChecked() {
        // Arrange: C major position 6, passed before A minor pentatonic
        let histories = [Self.noLongerAScale(passedOn: -5), Self.history()]

        // Act
        let check = Self.check(histories, onDay: 1)

        // Assert
        #expect(check == Self.aMinor)
    }

    @Test func aScaleNoLongerOfferedIsNeverTheOneReviewed() {
        // Arrange: both in the weekly turn, C major position 6 seen first
        let histories = [Self.noLongerAScale(passedOn: -5), Self.history()]

        // Act
        let review = ScalePath.seenLongestAgo(histories, on: Self.day(60), calendar: Self.calendar)

        // Assert
        #expect(review == Self.aMinor)
    }

    @Test func aScaleNoLongerOfferedIsNeverTheOneLearnedAgain() throws {
        // Arrange: it and D Dorian, off the path, both slipped
        let dorian = try #require(ScaleStep(id: "2-dorian-1"))
        let histories =
            [
                Self.noLongerAScale(passedOn: nil, coldRuns: [(day: 1, clean: false)]),
                Self.history(dorian, passedOn: nil, coldRuns: [(day: 1, clean: false)]),
            ] + ScalePath.beginner.map { Self.history($0) }

        // Act
        let next = ScalePath.nextToLearn(histories)

        // Assert
        #expect(next == dorian)
    }

    /// Progress's last stage: passed, and played clean from memory since,
    /// not merely played, as a miss from memory is recorded alike.
    @Test(arguments: [
        (coldRuns: [(day: 1, clean: true)], passedAgain: true),
        (coldRuns: [(day: 1, clean: false)], passedAgain: false),
        (coldRuns: [(day: 1, clean: true), (day: 3, clean: false)], passedAgain: false),
        (coldRuns: [(day: 1, clean: false), (day: 3, clean: true)], passedAgain: true),
        (coldRuns: [(day: -2, clean: true)], passedAgain: false),
        (coldRuns: [], passedAgain: false),
    ])
    func aScaleIsPassedAgainLaterWhenItsLatestRunFromMemorySinceWasClean(
        coldRuns: [(day: Int, clean: Bool)], passedAgain: Bool
    ) {
        // Arrange: passed on day 0, played from memory on the days given,
        // marked reviewed on the last
        let history = Self.history(coldRuns: coldRuns, reviewedOn: coldRuns.last?.day)

        // Act & Assert
        #expect(history.isPassedAgainLater == passedAgain)
    }

    @Test func aScaleNotPassedIsNotPassedAgain() {
        // Arrange: slipped after a clean run
        let history = Self.history(passedOn: nil, coldRuns: [(day: 1, clean: true)])

        // Act & Assert
        #expect(!history.isPassedAgainLater)
    }

    /// A read may stop at a scale's newest runs from memory
    /// (``ScaleHistory/runsWeighed(rules:)``): every check the scale path
    /// makes says the same of those alone as of every run, whatever was
    /// clean, after a pass, passed again amid them, or slipped.
    @Test(arguments: [2, 3])
    func theChecksWeighOnlyAScalesNewestRuns(missesToRelearn: Int) {
        // Arrange: each pattern of five runs from memory, four days apart
        var rules = PracticeRules()
        rules.missesToRelearn = missesToRelearn
        let histories = (0..<32).flatMap { pattern in
            let runs = (0..<5).map { (day: 1 + 4 * $0, clean: pattern >> $0 & 1 == 1) }
            return [nil, 0, 9].map { Self.history(passedOn: $0, coldRuns: runs) }
        }

        // Act
        let kept = ScaleHistory.runsWeighed(rules: rules)
        let newest = histories.map {
            ScaleHistory(
                scaleID: $0.scaleID, passedAt: $0.passedAt, reviewedAt: $0.reviewedAt,
                coldRuns: Array($0.coldRuns.suffix(kept)))
        }

        // Assert: the same of each, on every day for two months
        #expect(kept < 5)
        for (every, read) in zip(histories, newest) {
            #expect(read.isPassedAgainLater == every.isPassedAgainLater)
            #expect(read.slipsWithAMiss(rules: rules) == every.slipsWithAMiss(rules: rules))
            #expect(ScalePath.nextToLearn([read]) == ScalePath.nextToLearn([every]))
            for date in (0...60).map(Self.day) {
                #expect(
                    ScalePath.check([read], on: date, rules: rules, calendar: Self.calendar)
                        == ScalePath.check([every], on: date, rules: rules, calendar: Self.calendar)
                )
                #expect(
                    ScalePath.forDay([read], on: date, rules: rules, calendar: Self.calendar)
                        == ScalePath.forDay(
                            [every], on: date, rules: rules, calendar: Self.calendar))
                #expect(
                    read.isInWeeklyTurn(on: date, rules: rules, calendar: Self.calendar)
                        == every.isInWeeklyTurn(on: date, rules: rules, calendar: Self.calendar))
            }
        }
    }
}
