import Foundation
import Journal
import Testing

/// What a stretch of reps held each day, as getting better compares it:
/// the method's five clean in a row, never one lucky run.
@MainActor
struct HeldTempoEachDayTests {
    /// 2026-12-07 00:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_601_600)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func reps(_ bpms: [Int], clean: Bool = true, from start: Date) -> [RepRecord] {
        bpms.enumerated().map { index, bpm in
            RepRecord(
                isClean: clean, isColdRun: false, tempoBPM: bpm, playedAt: start + Double(index))
        }
    }

    @Test func eachDayHoldsItsFastestFiveCleanInARowNotItsFastestRun() {
        // Arrange: Monday 60 62 64 66 68 clean, then one lucky 90
        let reps = Self.reps([60, 62, 64, 66, 68, 90], from: Self.monday)

        // Act
        let held = Journal.heldTempoEachDay(of: reps, inARow: 5, calendar: Self.calendar)

        // Assert: the best five held at 62, not the lucky 90
        #expect(held == [Self.monday: 62])
    }

    @Test func aMissStartsTheCountAgainAndAColdRunIsLeftAside() {
        // Arrange: a clean cold run at 95, four at 70, a miss, five at 72
        let tuesday = Self.monday + 86_400
        let coldRun = RepRecord(isClean: true, isColdRun: true, tempoBPM: 95, playedAt: tuesday)
        let reps =
            [coldRun] + Self.reps([70, 70, 70, 70], from: tuesday + 1)
            + Self.reps([72], clean: false, from: tuesday + 5)
            + Self.reps([72, 72, 72, 72, 72], from: tuesday + 6)

        // Act
        let held = Journal.heldTempoEachDay(of: reps, inARow: 5, calendar: Self.calendar)

        // Assert
        #expect(held == [tuesday: 72])
    }
}
