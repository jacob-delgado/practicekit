import Practice
import Testing

struct PracticeProgressTests {
    @Test func fiveCleanInARowPasses() {
        // Act & Assert
        #expect(PracticeProgress.passed([false, true, true, true, true, true]))
        #expect(!PracticeProgress.passed([true, true, true, true, false, true]))
    }

    @Test func fivePracticeDaysWithoutAPassIsStuck() {
        // Act & Assert
        #expect(PracticeProgress.isStuck(passedByDay: [true, false, false, false, false, false]))
        #expect(!PracticeProgress.isStuck(passedByDay: [false, false, false, false, true]))
    }

    @Test func fewerThanFiveDaysIsTooSoonToSay() {
        // Act & Assert
        #expect(!PracticeProgress.isStuck(passedByDay: [false, false, false, false]))
    }

    @Test func fiveDaysWithoutABetterTempoIsStuck() {
        // Act & Assert: 80 BPM, then five days no faster
        #expect(PracticeProgress.tempo(bestByDay: [80, 78, 80, nil, 79, 80]) == .notMoving)
    }

    @Test func aFasterDayWithinFiveIsMoving() {
        // Act & Assert: 85 on the second day, four days since
        #expect(PracticeProgress.tempo(bestByDay: [80, 85, 85, 84, 85, 85]) == .moving)
    }

    @Test func withoutATempoTheTempoRuleCantSay() {
        // Act & Assert: nil, so the pass rule decides instead
        #expect(PracticeProgress.tempo(bestByDay: [nil, nil, nil, nil, nil, nil]) == .unknown)
    }

    @Test func aDaysPracticeMeetsTheGoalsItReaches() {
        // Arrange: a missed 95, then clean at 85, 90, 88 (warm), a cold run
        // first; 22 minutes
        let reps = [
            PracticeProgress.Rep(isClean: true, isColdRun: true, tempoBPM: 80),
            PracticeProgress.Rep(isClean: false, isColdRun: false, tempoBPM: 95),
            PracticeProgress.Rep(isClean: true, isColdRun: false, tempoBPM: 85),
            PracticeProgress.Rep(isClean: true, isColdRun: false, tempoBPM: 90),
            PracticeProgress.Rep(isClean: true, isColdRun: false, tempoBPM: 88),
        ]
        let day = PracticeProgress.DayTotals(reps: reps, minutes: 22)

        // Act & Assert: best clean 90; 3 clean in a row; 22 minutes
        #expect(day.isMet(.tempo, target: 90) && !day.isMet(.tempo, target: 92))
        #expect(day.isMet(.streak, target: 3) && !day.isMet(.streak, target: 4))
        #expect(day.isMet(.minutes, target: 20) && !day.isMet(.minutes, target: 30))
    }
}
