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
}
