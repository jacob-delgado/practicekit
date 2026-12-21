import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The library's songs as one read gives them after a scan
/// (`Journal.syncSongs`), each where its state puts it.
@MainActor
struct LibrarySongsTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_342_400)

    /// Harbor Road, as import first finds it.
    private static func harborRoad(_ id: SongID) -> FoundSong {
        FoundSong(id: id, title: "Harbor Road", recordingSeconds: 214.5, stemsID: UUID())
    }

    /// A scan reads the library's songs in one go, each where its state
    /// puts it, as the journal's own reads say: the songs ready among the
    /// folders found listed, one cut short finished first; the songs in
    /// the Trash there, the newest first; both named; a folder with no
    /// record named back; and a song still importing nowhere.
    @Test func aScanReadsEachSongWhereItsStateSays() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let (ready, cutShort, importing, unknown) = (SongID(), SongID(), SongID(), SongID())
        let (trashedFirst, trashedLast) = (SongID(), SongID())
        for song in [ready, trashedFirst, trashedLast] {
            try journal.begin(Self.harborRoad(song), at: Self.noon)
            try journal.finish(song, at: Self.noon)
        }
        try journal.begin(Self.harborRoad(cutShort), at: Self.noon)
        try journal.begin(Self.harborRoad(importing), at: Self.noon + 10)
        let (firstFolder, lastFolder) = (
            URL(filePath: "/Trash/First", directoryHint: .isDirectory),
            URL(filePath: "/Trash/Last", directoryHint: .isDirectory)
        )
        try journal.moveToTrash(trashedFirst, to: firstFolder, at: Self.noon + 1)
        try journal.moveToTrash(trashedLast, to: lastFolder, at: Self.noon + 2)
        let folders: Set = [ready, cutShort, importing, unknown]

        // Act
        let read = try journal.syncSongs(folders, scanStartedAt: Self.noon + 5)

        // Assert
        #expect(Set(read.listed.keys) == [ready, cutShort])
        #expect(read.listed == (try journal.songs(withIDs: folders)))
        #expect(read.withoutDetails == [unknown])
        #expect(read.names == SongNames(try journal.songTitles()))
        #expect(read.names[importing] == SongNames.noneKept)
        #expect(
            read.inTrash == [
                TrashedSong(
                    id: trashedLast, title: "Harbor Road", since: Self.noon + 2,
                    folder: lastFolder),
                TrashedSong(
                    id: trashedFirst, title: "Harbor Road", since: Self.noon + 1,
                    folder: firstFolder),
            ])
    }
}
