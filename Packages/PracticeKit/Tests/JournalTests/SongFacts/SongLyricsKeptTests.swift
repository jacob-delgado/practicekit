import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Morning Light" names in these tests.
private let morningLight = SongID()

/// A song's lyrics, kept in the journal for everyone, line by line, and
/// the mark a person's removal leaves, so they aren't looked up again
/// unasked.
@MainActor
struct SongLyricsKeptTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static let timed = SongLyrics(lines: [
        .init(time: 5.25, text: "Down along the harbor road"), .init(time: 9, text: ""),
        .init(time: 12.5, text: "The lanterns swing"),
    ])

    @Test func lyricsAreKeptLineByLineInOrder() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)

        // Act
        try journal.keepLyrics(Self.timed, of: harborRoad)

        // Assert: a gap between verses kept as a line of no words
        #expect(try journal.lyrics(of: harborRoad) == Self.timed)
        #expect(try journal.lyrics(of: morningLight) == nil)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func plainLyricsKeepNoTimes() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        let plain = SongLyrics(lines: [
            .init(time: nil, text: "One"), .init(time: nil, text: "Two"),
        ])

        // Act
        try journal.keepLyrics(plain, of: harborRoad)

        // Assert
        let kept = try #require(try journal.lyrics(of: harborRoad))
        #expect(kept == plain)
        #expect(!kept.isTimed)
    }

    @Test func lyricsKeptAgainReplaceTheLinesThereWere() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepLyrics(Self.timed, of: harborRoad)
        let shorter = SongLyrics(lines: [.init(time: 1, text: "Only line")])

        // Act
        try journal.keepLyrics(shorter, of: harborRoad)

        // Assert
        #expect(try journal.lyrics(of: harborRoad) == shorter)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func removedLyricsAreGoneAndMarkedRemoved() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepLyrics(Self.timed, of: harborRoad)

        // Act
        try journal.removeLyrics(of: harborRoad, at: Self.noon)

        // Assert
        #expect(try journal.lyrics(of: harborRoad) == nil)
        #expect(try journal.lyricsWereRemoved(of: harborRoad))
        #expect(try journal.invariantViolations() == [])
    }

    @Test func lyricsKeptAgainAreNoLongerRemoved() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.removeLyrics(of: harborRoad, at: Self.noon)

        // Act
        try journal.keepLyrics(Self.timed, of: harborRoad)

        // Assert
        #expect(try !journal.lyricsWereRemoved(of: harborRoad))
        #expect(try journal.lyrics(of: harborRoad) == Self.timed)
        #expect(try journal.invariantViolations() == [])
    }

    @Test func lyricsNeverKeptWereNeverRemoved() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)

        // Act
        let removed = try journal.lyricsWereRemoved(of: harborRoad)

        // Assert
        #expect(!removed)
    }

    @Test func lyricsOfASongNotReadyAreRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.keepLyrics(Self.timed, of: morningLight)
        }
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.removeLyrics(of: morningLight, at: Self.noon)
        }
        #expect(try journal.lyrics(of: morningLight) == nil)
        #expect(try !journal.lyricsWereRemoved(of: morningLight))
    }
}
