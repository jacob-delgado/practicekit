import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// Songs PracticeKit has no details for: folders a scan finds that the
/// journal has no record of, and Add Again, which lists each with what
/// its folder still holds.
@MainActor
struct AddAgainTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_342_400)

    /// What Add Again finds of Harbor Road's folder.
    private static func harborRoad(_ id: SongID, stemsID: UUID = UUID()) -> FoundSong {
        FoundSong(
            id: id, title: "Harbor Road", artist: "The Tide", recordingSeconds: 214.5,
            recordingTuningSemitones: -0.18, stemsID: stemsID, foundTempoBPM: 92)
    }

    /// A folder whose song is ready, or still importing, has a record; a
    /// folder of neither is one the journal has no details for.
    @Test func aScanNamesTheFoldersTheJournalHasNoRecordOf() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let (ready, importing, unknown) = (SongID(), SongID(), SongID())
        try journal.begin(Self.harborRoad(ready), at: Self.noon)
        try journal.finish(ready, at: Self.noon)
        try journal.begin(Self.harborRoad(importing), at: Self.noon)

        // Act
        let withoutDetails = try journal.syncSongs(
            [ready, importing, unknown], scanStartedAt: Self.noon - 5
        ).withoutDetails

        // Assert
        #expect(withoutDetails == [unknown])
    }

    /// A song added again is listed at once with what its folder held: its
    /// tracks, at no gain, its length, tempo and tuning found again, and
    /// its tab; a scan after names it no more.
    @Test func aSongAddedAgainIsListedWithWhatItsFolderHeld() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let (song, stemsID, tab) = (SongID(), UUID(), AdoptedTab())

        // Act
        try journal.addAgain(Self.harborRoad(song, stemsID: stemsID), tab: tab, at: Self.noon)

        // Assert
        #expect(
            try journal.songs(withIDs: [song]) == [
                song: SongFacts(
                    title: "Harbor Road", artist: "The Tide", recordingSeconds: 214.5,
                    recordingTuningSemitones: -0.18, stemsID: stemsID,
                    tempo: SongTempo(foundBPM: 92), tab: tab)
            ])
        #expect(try journal.syncSongs([song], scanStartedAt: Self.noon + 5).withoutDetails == [])
        #expect(try journal.songTitles() == [song: "Harbor Road"])
    }

    /// History may name a song added again, as it may any song listed.
    @Test func historyMayNameASongAddedAgain() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let song = SongID()
        try journal.addAgain(Self.harborRoad(song), tab: nil)

        // Act
        try journal.setStatus(.workingOn, of: song, for: sam)

        // Assert
        #expect(try journal.statuses(for: sam) == [song: .workingOn])
        #expect(try journal.invariantViolations() == [])
    }

    /// Two windows may add a song again at once: the second finds it known,
    /// and leaves it as the first, or a person since, made it.
    @Test func addingAgainASongTheJournalKnowsLeavesItAsItIs() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.addAgain(Self.harborRoad(song), tab: nil)
        try journal.setTitle("Harbor Road (live)", ofSong: song)

        // Act
        try journal.addAgain(Self.harborRoad(song), tab: AdoptedTab())

        // Assert
        let facts = try journal.songs(withIDs: [song])[song]
        #expect(facts?.title == "Harbor Road (live)")
        #expect(facts?.tab == nil)
    }
}
