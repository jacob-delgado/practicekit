import Foundation
import Pipeline
import Testing

/// Why a song wasn't exported, from what its export threw, said with
/// what to do.
struct ExportFailureTests {
    @Test(arguments: [
        (SongExporter.Failure.mixesNotRead as any Error, ExportFailure.mixesNotRead),
        (SongExporter.Failure.noStems, .unexpected),
    ])
    func aFailureIsNamedByWhatWasThrown(thrown: any Error, failure: ExportFailure) {
        // Act
        let named = ExportFailure(thrown)

        // Assert
        #expect(named == failure)
    }

    @Test func eachSentenceNamesTheSongAndWhatToDo() {
        // Arrange
        let failures: [ExportFailure] = [
            .tuningDamaged(setAside: "transpose.damaged.txt"), .tuningUnread, .mixesNotRead,
            .unexpected,
        ]

        // Act
        let sentences = failures.map { $0.explanation(for: "Harbor Road") }

        // Assert: the song named, and no two alike
        #expect(sentences.allSatisfy { $0.contains("Harbor Road") })
        #expect(Set(sentences).count == failures.count)
    }
}
