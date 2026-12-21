import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Morning Light" names in these tests.
private let morningLight = SongID()

/// When a lookup last found no cover art for a song, the same for
/// everyone, so it isn't asked again for a while.
@MainActor
struct CoverArtNotFoundTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aLookupThatFoundNoCoverArtIsNoted() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)

        // Act
        try journal.noteCoverArtNotFound(of: harborRoad, at: Self.noon)

        // Assert: none noted for a song never looked up
        let noted = try journal.coverArtNotFoundAt(of: [harborRoad, morningLight])
        #expect(noted == [harborRoad: Self.noon])
    }

    @Test func theLatestLookupThatFoundNoneIsNoted() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.noteCoverArtNotFound(of: harborRoad, at: Self.noon)
        let later = Self.noon.addingTimeInterval(86_400 * 40)

        // Act
        try journal.noteCoverArtNotFound(of: harborRoad, at: later)

        // Assert
        #expect(try journal.coverArtNotFoundAt(of: [harborRoad]) == [harborRoad: later])
    }

    @Test func noCoverArtIsNotedForASongNotReady() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.noteCoverArtNotFound(of: morningLight, at: Self.noon)
        }
        #expect(try journal.coverArtNotFoundAt(of: [morningLight]).isEmpty)
    }
}
