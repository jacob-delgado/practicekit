import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Tracks an earlier build set aside go to the Trash at the next launch,
/// never deleted, under a name that says what they are: their song's,
/// numbered beside another of the name, as the Finder numbers a copy.
@MainActor
struct EarlierTracksTrashTests {
    @Test func tracksAnEarlierBuildSetAsideGoToTheTrashAtTheNextLaunch() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let stems = try ImportSweepTests.tracksSetAside(in: workspace, on: mac)
        let trash = FakeTrash(in: workspace)

        // Act: this run opens the library
        let swept = await ImportSweepTests.sweep(workspace, on: mac, trash: trash)

        // Assert: found in the Trash, not deleted, and said; nothing left
        // hidden
        #expect(trash.names == ["Earlier tracks of a song"])
        #expect(trash.holds("Earlier tracks of a song/\(stems)/drums.flac"))
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.trashed.map(\.lastPathComponent) == ["Earlier tracks of a song"])
        #expect(
            swept.sentence
                == "Tracks an interrupted import left are in the Trash, as “Earlier tracks of a song”."
        )
    }

    /// The Trash keeps two items of one name apart by its own names
    /// ("replaced 2"), which say nothing: the second gets the name, numbered.
    @Test func tracksTwoImportsSetAsideGoToTheTrashNumbered() async throws {
        // Arrange: two runs that each stopped dead with tracks aside
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        try ImportSweepTests.tracksSetAside(in: workspace, on: mac)
        try ImportSweepTests.tracksSetAside(in: workspace, on: mac)
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = await ImportSweepTests.sweep(workspace, on: mac, trash: trash)

        // Assert: both named, the second numbered, and both said
        #expect(trash.names == ["Earlier tracks of a song", "Earlier tracks of a song 2"])
        #expect(
            swept.sentence
                == "Tracks an interrupted import left are in the Trash, as “Earlier tracks of a song” and “Earlier tracks of a song 2”."
        )
    }

    /// Tracks set aside are named for their song in the Trash, as the
    /// journal titles it, where "a song 2" read as a song called "2";
    /// one the journal can't title is "a song".
    @Test func tracksSetAsideGoToTheTrashNamedForTheirSong() async throws {
        // Arrange: Harbor Road's tracks aside twice, and an unknown song's
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let song = SongID()
        try workspace.songs.begin(
            FoundSong(id: song, title: "Harbor Road", recordingSeconds: 2, stemsID: UUID()))
        try workspace.songs.finish(song)
        try ImportSweepTests.tracksSetAside(in: workspace, on: mac, of: song)
        try ImportSweepTests.tracksSetAside(in: workspace, on: mac, of: song)
        try ImportSweepTests.tracksSetAside(in: workspace, on: mac)
        let trash = FakeTrash(in: workspace)

        // Act
        await ImportSweepTests.sweep(workspace, on: mac, trash: trash)

        // Assert
        #expect(
            trash.names == [
                "Earlier tracks of Harbor Road", "Earlier tracks of Harbor Road 2",
                "Earlier tracks of a song",
            ])
    }
}
