import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Morning Light" names in these tests.
private let morningLight = SongID()

/// A song's tab, as the journal keeps it for everyone: which file it is,
/// by its identity, and how it lies over the recording, all three
/// together or none.
@MainActor
struct SongTabKeptTests {
    private static let riff = AdoptedTab(startSeconds: 2.5, beatsPerQuarter: 2)

    @Test func aTabAdoptedIsTheSongsForEveryone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)

        // Act
        try journal.setTab(Self.riff, ofSong: harborRoad)

        // Assert
        let facts = try journal.songs(withIDs: [harborRoad, morningLight])
        #expect(facts[harborRoad]?.tab == Self.riff)
        #expect(facts[morningLight]?.tab == nil)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aTabPlacedAgainKeepsItsIdentity() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.setTab(Self.riff, ofSong: harborRoad)
        var moved = Self.riff
        moved.startSeconds = 4
        moved.beatsPerQuarter = 1

        // Act
        try journal.setTab(moved, ofSong: harborRoad)

        // Assert
        #expect(try journal.songs(withIDs: [harborRoad])[harborRoad]?.tab == moved)
    }

    @Test func aTabRemovedLeavesNoneOfItsColumns() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.setTab(Self.riff, ofSong: harborRoad)

        // Act
        try journal.setTab(nil, ofSong: harborRoad)

        // Assert
        #expect(try journal.songs(withIDs: [harborRoad])[harborRoad]?.tab == nil)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func importingASongAgainKeepsItsTab() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.setTab(Self.riff, ofSong: harborRoad)

        // Act
        try journal.updateFound(
            FoundSong(id: harborRoad, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID()))

        // Assert
        #expect(try journal.songs(withIDs: [harborRoad])[harborRoad]?.tab == Self.riff)
    }

    @Test func aTabOfASongNotReadyIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setTab(Self.riff, ofSong: morningLight)
        }
    }
}
