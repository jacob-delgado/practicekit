import Foundation
@_spi(DerivedFactsTesting) import Journal
import PracticeVocabulary
import Testing

/// The fingerprint of the folds a person's derived rows are built with:
/// the same in every process, moved by a rule, and made over a golden
/// history the journal's own writes fold the same.
struct DerivedFactsFingerprintTests {
    /// The fingerprint this build's folds give. When it moves, find out
    /// why before you accept it: a fold's output changed, and every
    /// person's derived rows will be rebuilt as the app opens.
    private static let pinned = "e0a09ba36e0893dfb387a09020675760de3a803f0fc9145a73f00895b004fa37"

    @Test
    func theFingerprintIsItsPinnedLiteralInEachFreshProcess() async throws {
        // Act
        let first = await #expect(processExitsWith: .success, observing: [\.standardOutputContent])
        {
            print(Journal.derivedFactsFingerprint, terminator: "")
        }
        let second = await #expect(processExitsWith: .success, observing: [\.standardOutputContent])
        {
            print(Journal.derivedFactsFingerprint, terminator: "")
        }

        // Assert
        let printed = [first, second].map { result in
            result.flatMap { String(bytes: $0.standardOutputContent, encoding: .utf8) }
        }
        #expect(printed == [Self.pinned, Self.pinned])
        #expect(Journal.derivedFactsFingerprint == Self.pinned)
    }

    @Test
    func changingHowManyCleanInARowHoldChangesTheFingerprint() {
        // Act
        let fewer = Journal.derivedFactsFingerprint(inARow: PracticeMethod.cleanInARow - 1)

        // Assert
        #expect(fewer != Journal.derivedFactsFingerprint)
        #expect(
            Journal.derivedFactsFingerprint(inARow: PracticeMethod.cleanInARow)
                == Journal.derivedFactsFingerprint)
    }

    @Test @MainActor
    func theGoldenHistoryWrittenThroughTheJournalFoldsAsItsValues() throws {
        // Arrange
        let journal = try Journal.uncheckedInMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try GoldenWriter.writeAll(for: sam, in: journal)

        // Assert
        let days = GoldenWriter.everyDay
        #expect(try journal.daySummaries(of: sam, days: days) == GoldenWriter.daySummaries)
        #expect(try journal.reviewFacts(of: sam) == GoldenWriter.reviewFacts)
        #expect(try journal.quizStandings(of: sam, days: days) == GoldenWriter.quizStandings)
        #expect(try journal.quizRecall(of: sam).latest == GoldenWriter.latestAnswers)
    }
}
