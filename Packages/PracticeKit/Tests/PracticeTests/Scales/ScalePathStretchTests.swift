import Foundation
import Practice
import Testing
import Theory

/// The stretch of the path the scale step shows beside a scale being
/// learned: where it sits, what came before it and what comes next.
struct ScalePathStretchTests {
    private static let path = ScalePath.beginner
    private static let november20 = Date(timeIntervalSince1970: 1_795_132_800)

    private static func passed(_ step: ScaleStep, on date: Date = november20) -> ScaleHistory {
        ScaleHistory(scaleID: step.id, passedAt: date, reviewedAt: nil, coldRuns: [])
    }

    @Test func theStretchIsTheScaleBeforeItAndTheThreeAfter() throws {
        // Arrange: the first scale passed, the second being learned
        let histories = [Self.passed(Self.path[0])]

        // Act
        let stretch = try #require(ScalePath.stretch(around: Self.path[1], histories: histories))

        // Assert
        #expect(stretch.rows.map(\.step) == Array(Self.path[0...4]))
        #expect(
            stretch.rows.map(\.status) == [.passed(Self.november20), .now, .next, .notYet, .notYet])
        #expect((stretch.number, stretch.count) == (2, Self.path.count))
    }

    @Test func theFirstScaleStartsTheStretch() throws {
        // Act
        let rows = try #require(ScalePath.stretch(around: Self.path[0], histories: [])).rows

        // Assert
        #expect(rows.map(\.step) == Array(Self.path[0...3]))
        #expect(rows.map(\.status) == [.now, .next, .notYet, .notYet])
    }

    @Test func aScalePassedAheadOfItsTurnSaysWhen() throws {
        // Arrange: the second marked known while the first is learned
        let histories = [Self.passed(Self.path[1])]

        // Act
        let rows = try #require(ScalePath.stretch(around: Self.path[0], histories: histories)).rows

        // Assert: the next to learn is the first not passed
        #expect(rows.map(\.status) == [.now, .passed(Self.november20), .next, .notYet])
    }

    @Test func aScaleChosenAheadOfTheNextLeavesTheOneBeforeNotYetPassed() throws {
        // Act: the third chosen with nothing passed
        let rows = try #require(ScalePath.stretch(around: Self.path[2], histories: [])).rows

        // Assert
        #expect(rows.map(\.step) == Array(Self.path[1...5]))
        #expect(rows.map(\.status) == [.notYet, .now, .next, .notYet, .notYet])
    }

    @Test func aScaleOffThePathHasNoStretch() {
        // Arrange: chosen off the path
        let chosen = ScaleStep(Scale(key: PitchClass(2), type: .major), .number(2))

        // Act & Assert
        #expect(ScalePath.stretch(around: chosen, histories: []) == nil)
    }
}
