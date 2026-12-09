import Practice
import Testing

/// Where a pass leaves the tempo (docs/design.md, *The method*: tempo up
/// after 5 clean in a row on 2 separate days).
struct TempoLadderTests {
    private typealias Ladder = PracticeProgress.TempoLadder

    @Test func aFirstDaysPassIsPlayedAgainOnAnotherDay() {
        // Act
        let ladder = Ladder(passedBPM: 80, earlierDays: [], fullSpeedBPM: 92)

        // Assert
        #expect(ladder.next == .again)
        #expect(ladder.nextTime == "Next time: 80 BPM again.")
    }

    @Test func aPassOnASecondDayStepsTheTempoUp() {
        // Act
        let ladder = Ladder(passedBPM: 80, earlierDays: [75, 80], fullSpeedBPM: 92)

        // Assert
        #expect(ladder.next == .up(toBPM: 85))
        #expect(ladder.nextTime == "Next time: 85 BPM.")
    }

    @Test(arguments: [(earlier: 85, steps: true), (earlier: 75, steps: false)])
    func anEarlierDayCountsWhenItPassedThisTempoOrFaster(earlier: Int, steps: Bool) {
        // Act
        let ladder = Ladder(passedBPM: 80, earlierDays: [earlier], fullSpeedBPM: 92)

        // Assert
        #expect(ladder.next == (steps ? .up(toBPM: 85) : .again))
    }

    @Test func theStepUpStopsAtFullSpeed() {
        // Act
        let ladder = Ladder(passedBPM: 90, earlierDays: [90], fullSpeedBPM: 92)

        // Assert
        #expect(ladder.next == .up(toBPM: 92))
        #expect(ladder.nextTime == "Next time: full speed (92 BPM).")
    }

    @Test(arguments: [92, 96])
    func atFullSpeedTheLadderIsClimbed(passed: Int) {
        // Act
        let ladder = Ladder(passedBPM: passed, earlierDays: [], fullSpeedBPM: 92)

        // Assert
        #expect(ladder.next == .fullSpeed)
        #expect(ladder.nextTime == "Next time: full speed (92 BPM) again.")
    }

    @Test func withoutAFullSpeedTheTempoStepsUpWithoutEnd() {
        // Act
        let ladder = Ladder(passedBPM: 200, earlierDays: [200], fullSpeedBPM: nil)

        // Assert
        #expect(ladder.next == .up(toBPM: 205))
    }

    @Test func aStepUpIsAShareOfTheSongsFullSpeed() {
        // Arrange: 5 BPM a step at 100 BPM is 10 on a song of 200
        let fullSpeed = 200

        // Act
        let ladder = Ladder(passedBPM: 140, earlierDays: [140], fullSpeedBPM: fullSpeed)

        // Assert
        #expect(ladder.next == .up(toBPM: 150))
    }

    @Test func theDaysAndTheStepAreTheRules() {
        // Arrange: 3 days to step up, 10 BPM a step
        var rules = PracticeRules()
        rules.daysToTempoUp = 3
        rules.tempoUp = 10

        // Act
        let twoDays = Ladder(passedBPM: 80, earlierDays: [80], fullSpeedBPM: 100, rules: rules)
        let threeDays = Ladder(
            passedBPM: 80, earlierDays: [80, 82], fullSpeedBPM: 100, rules: rules)

        // Assert
        #expect(twoDays.next == .again)
        #expect(threeDays.next == .up(toBPM: 90))
    }

    @Test func itSaysWhatPassingMeansAndHowTheLadderClimbs() {
        // Act
        let ladder = Ladder(passedBPM: 80, earlierDays: [], fullSpeedBPM: 92)

        // Assert
        #expect(
            ladder.meaning
                == "That means it's reliable at 80 BPM, not luck. A tempo passed on 2 separate days steps up, until full speed (92 BPM)."
        )
    }

    @Test func withoutAFullSpeedTheLadderHasNoTop() {
        // Act
        let ladder = Ladder(passedBPM: 80, earlierDays: [], fullSpeedBPM: nil)

        // Assert
        #expect(
            ladder.meaning
                == "That means it's reliable at 80 BPM, not luck. A tempo passed on 2 separate days steps up."
        )
    }

    @Test func atFullSpeedItSaysSo() {
        // Act
        let ladder = Ladder(passedBPM: 92, earlierDays: [], fullSpeedBPM: 92)

        // Assert
        #expect(ladder.meaning == "That means it's reliable at full speed, not luck.")
    }
}
