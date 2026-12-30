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
    private static let pinned = "cf53374dcad2b3146224ed27117f344bdda7145010af2e240a759d6fb40a4052"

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
        let fewer = Journal.derivedFactsFingerprint(
            inARow: PracticeMethod.cleanInARow - 1, rowsRevision: Journal.derivedRowsRevision)

        // Assert
        #expect(fewer != Journal.derivedFactsFingerprint)
        #expect(
            Journal.derivedFactsFingerprint(
                inARow: PracticeMethod.cleanInARow, rowsRevision: Journal.derivedRowsRevision)
                == Journal.derivedFactsFingerprint)
    }

    @Test
    func changingTheRowsRevisionChangesTheFingerprint() {
        // Act
        let next = Journal.derivedFactsFingerprint(
            inARow: PracticeMethod.cleanInARow, rowsRevision: Journal.derivedRowsRevision + 1)

        // Assert
        #expect(next != Journal.derivedFactsFingerprint)
    }

    @Test @MainActor
    func theFingerprintHashesTheDerivedRowsLaidOutAsTheJournalLaysThemOut() {
        // Arrange
        let named = Journal.derivedModels.union(Journal.derivedColumns.keys)

        // Act
        let layout = Journal.derivedRowsLayout

        // Assert
        #expect(
            layout
                == Journal.shape.layout(
                    ofModels: Journal.derivedModels, columns: Journal.derivedColumns))
        #expect(named.allSatisfy { layout.contains("model \($0)") })
        #expect(
            Journal.derivedColumns.values.joined().allSatisfy { column in
                layout.contains { $0.hasPrefix("  \(column): ") }
            })
    }

    @Test @MainActor
    func theGoldenHistoryWrittenThroughTheJournalFoldsAsItsValues() async throws {
        // Arrange
        let journal = try Journal.uncheckedInMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try await GoldenWriter.writeAll(for: sam, in: journal)

        // Assert
        let days = GoldenWriter.everyDay
        #expect(try journal.daySummaries(of: sam, days: days) == GoldenWriter.daySummaries)
        #expect(try journal.reviewFacts(of: sam) == GoldenWriter.reviewFacts)
        #expect(try journal.quizStandings(of: sam, days: days) == GoldenWriter.quizStandings)
        #expect(try journal.quizRecall(of: sam).latest == GoldenWriter.latestAnswers)
    }
}
