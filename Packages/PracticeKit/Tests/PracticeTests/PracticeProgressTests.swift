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
}
