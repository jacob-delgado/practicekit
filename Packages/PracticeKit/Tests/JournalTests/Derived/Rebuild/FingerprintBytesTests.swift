import Foundation
@_spi(DerivedFactsTesting) import Journal
import PracticeVocabulary
import Testing

/// The fingerprint writes every field of each fold's facts: one it
/// skipped would stay still when only that field's rule changed, and
/// everyone's rows would keep the old field. Each facts type's fields
/// are counted by `Mirror`, so a field added fails here until it is
/// changed below, and written.
struct FingerprintBytesTests {
    @Test func everyFieldOfASongsDayIsWritten() {
        // Arrange
        let day = SongDayFacts(
            practiced: true, ranThrough: true, heldSpeed: 0.8, fastestSpeed: 0.9, bestSpeed: 1,
            coldRun: DayColdRun(speed: 0.7, isClean: true, isGuitarOff: true, isKeyShifted: true),
            coldRanOverAPart: true, passed: true, lastSpeed: 0.85)
        let changes: [(inout SongDayFacts) -> Void] = [
            { $0.practiced = false }, { $0.ranThrough = false }, { $0.heldSpeed = 0.81 },
            { $0.fastestSpeed = 0.91 }, { $0.bestSpeed = nil }, { $0.coldRun = nil },
            { $0.coldRanOverAPart = false }, { $0.passed = false }, { $0.lastSpeed = 0.86 },
        ]

        // Act
        let moved = Self.moved(day, by: changes) { $0.add($1) }

        // Assert
        #expect(moved == Mirror(reflecting: day).children.count)
    }

    @Test func everyFieldOfADaysColdRunIsWritten() {
        // Arrange
        let coldRun = DayColdRun(speed: 0.7, isClean: true, isGuitarOff: true, isKeyShifted: true)
        let day = SongDayFacts(coldRun: coldRun)
        let changes: [(inout SongDayFacts) -> Void] = [
            { $0.coldRun?.speed = 0.71 }, { $0.coldRun?.isClean = false },
            { $0.coldRun?.isGuitarOff = false }, { $0.coldRun?.isKeyShifted = false },
        ]

        // Act
        let moved = Self.moved(day, by: changes) { $0.add($1) }

        // Assert
        #expect(moved == Mirror(reflecting: coldRun).children.count)
    }

    @Test func everyFieldOfASectionsDayIsWritten() {
        // Arrange
        let day = SectionDayFacts(heldSpeed: 0.6, fastestSpeed: 0.7, bestSpeed: 0.75)
        let changes: [(inout SectionDayFacts) -> Void] = [
            { $0.heldSpeed = nil }, { $0.fastestSpeed = 0.71 }, { $0.bestSpeed = 0.76 },
        ]

        // Act
        let moved = Self.moved(day, by: changes) { $0.add($1) }

        // Assert
        #expect(moved == Mirror(reflecting: day).children.count)
    }

    @Test func everyFieldOfASongsReviewsIsWritten() {
        // Arrange
        let reviews = ReviewFacts(
            lastWholeReviewAt: Date(timeIntervalSince1970: 0), stoppedInARow: 2)
        let changes: [(inout ReviewFacts) -> Void] = [
            { $0.lastWholeReviewAt = nil }, { $0.stoppedInARow = 1 },
        ]

        // Act
        let moved = Self.moved(reviews, by: changes) { $0.add($1) }

        // Assert
        #expect(moved == Mirror(reflecting: reviews).children.count)
    }

    @Test func everyFieldOfAQuizDayAndItsStandingsIsWritten() {
        // Arrange
        let standing = QuizStanding(rating: 900, answered: 3, best: .developing)
        let quizDay = QuizDayFacts(
            standings: [.chords: standing], misses: [.chords: 1], answerCount: 3,
            namedAnswerCount: 2, rightAnswerCount: 1)
        let changes: [(inout QuizDayFacts) -> Void] = [
            { $0.standings = [:] }, { $0.misses = [:] }, { $0.answerCount = 4 },
            { $0.namedAnswerCount = 3 }, { $0.rightAnswerCount = 2 },
        ]
        let standingChanges: [(inout QuizDayFacts) -> Void] = [
            { $0.standings[.chords] = QuizStanding(rating: 901, answered: 3, best: .developing) },
            { $0.standings[.chords] = QuizStanding(rating: 900, answered: 4, best: .developing) },
            { $0.standings[.chords] = QuizStanding(rating: 900, answered: 3, best: .beginner) },
        ]

        // Act
        let moved = Self.moved(quizDay, by: changes) { $0.add($1) }
        let standingMoved = Self.moved(quizDay, by: standingChanges) { $0.add($1) }

        // Assert
        #expect(moved == Mirror(reflecting: quizDay).children.count)
        #expect(standingMoved == Mirror(reflecting: standing).children.count)
    }

    @Test func everyFieldOfAQuestionsLatestAnswerIsWritten() throws {
        // Arrange
        let day = try #require(DayNumber(rawValue: 20_000))
        let next = try #require(DayNumber(rawValue: 20_001))
        let latest = QuizLatestAnswer(day: day, order: 2, outcome: .right)
        let changes: [(inout QuizLatestAnswer) -> Void] = [
            { $0 = QuizLatestAnswer(day: next, order: 2, outcome: .right) },
            { $0 = QuizLatestAnswer(day: day, order: 3, outcome: .right) },
            { $0 = QuizLatestAnswer(day: day, order: 2, outcome: .wrong) },
        ]

        // Act
        let moved = Self.moved(latest, by: changes) { $0.add($1) }

        // Assert
        #expect(moved == Mirror(reflecting: latest).children.count)
    }

    /// How many of `changes`, each made alone to `facts`, move the bytes
    /// `add` writes of it.
    private static func moved<Facts>(
        _ facts: Facts, by changes: [(inout Facts) -> Void],
        add: (inout FingerprintBytes, Facts) -> Void
    ) -> Int {
        func bytes(_ facts: Facts) -> Data {
            var bytes = FingerprintBytes()
            add(&bytes, facts)
            return bytes.data
        }
        let before = bytes(facts)
        return changes.count { change in
            var changed = facts
            change(&changed)
            return bytes(changed) != before
        }
    }
}
