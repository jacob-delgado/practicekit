import Combine
import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// Every window holding a person's time with a song takes each change to
/// it the journal keeps: a play just kept adds to it, and practice has it
/// read again.
@MainActor
struct SongTimeChangeTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)

    @Test func keepingAPlayOfASongTellsWhoseTimeChanged() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let told = try SongTimeChange.told(on: songA) {
            try journal.recordPlay(of: songA, for: sam, from: Self.start, seconds: 90)
        }

        // Assert
        #expect(told.map(\.person) == [sam.id])
        #expect(told.map { $0.change.play != nil } == [true])
    }

    @Test func aMomentOfPlayingTellsNothing() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let told = try SongTimeChange.told(on: songA) {
            try journal.recordPlay(of: songA, for: sam, from: Self.start, seconds: 0.4)
        }

        // Assert
        #expect(told.isEmpty)
    }

    @Test func countingAPlayOfASongAsPracticeTellsOfPractice() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let play = try #require(
            try journal.recordPlay(of: songA, for: sam, from: Self.start, seconds: 90))

        // Act
        let told = try SongTimeChange.told(on: songA) { try journal.countAsPractice(play) }

        // Assert
        #expect(told == [SongTimeChange(person: sam.id, song: songA, change: .practiced)])
    }
}

extension SongTimeChange {
    /// The changes to a time with `song` the journal tells of, from the
    /// moment it is called until `act` returns: tests run side by side,
    /// so another test's song is never this one's.
    @MainActor
    static func told(on song: SongID, during act: () throws -> Void) rethrows -> [SongTimeChange] {
        try told(on: [song], during: act)
    }

    /// The changes to a time with any of `songs` the journal tells of, in
    /// the order told, from the moment it is called until `act` returns.
    @MainActor
    static func told(
        on songs: [SongID], during act: () throws -> Void
    ) rethrows -> [SongTimeChange] {
        var told: [SongTimeChange] = []
        let listening = NotificationCenter.default.publisher(for: Journal.songTimeChanged)
            .compactMap { $0.object as? SongTimeChange }
            .filter { songs.contains($0.song) }
            .sink { told.append($0) }
        defer { listening.cancel() }
        try act()
        return told
    }
}

extension SongTimeChange.Change {
    /// The play kept; nil for practice.
    var play: SongPlay? {
        if case .played(let play) = self { play } else { nil }
    }
}
