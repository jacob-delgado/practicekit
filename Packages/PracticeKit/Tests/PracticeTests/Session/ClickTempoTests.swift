import Foundation
import Practice
import Testing

struct ClickTempoTests {
    /// The next day from today whose warm-up is `exercise`'s kind.
    private static func day(where matches: (WarmUp) -> Bool) throws -> Date {
        try #require(
            (0..<7).map { Date.now.addingTimeInterval(Double($0) * 86_400) }
                .first { matches(WarmUp.exercise(on: $0)) })
    }

    @Test func theWarmUpAndTheScaleStartTheClickAtTheirTempo() throws {
        // Arrange
        let spiderDay = try Self.day { $0 == .spider }

        // Act
        let warmUp = PracticeStep.drill(.warmUp).clickTempo(on: spiderDay)
        let scale = PracticeStep.drill(.scale(.nextOnPath)).clickTempo(on: spiderDay)

        // Assert: the warm-up at its 60, the scale gate's first part at 80
        #expect(warmUp == WarmUp.tempoBPM)
        #expect(scale == GatePart.oneNotePerClick.tempoBPM)
    }

    @Test func stepsWithoutATempoLeaveTheClickAlone() throws {
        // Arrange
        let looseningDay = try Self.day { $0 == .loosening }

        // Act
        let tempos = [PracticeStep.tune, .rest, .drill(.warmUp)].map {
            $0.clickTempo(on: looseningDay)
        }

        // Assert: tuning, a break and the loosening day keep no time
        #expect(tempos.allSatisfy { $0 == nil })
    }
}
