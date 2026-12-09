import Foundation
import Library
import Testing

/// A song's tempo saved together with what changes with it (the
/// journal's runs), and put back when that fails.
struct SongInfoSavingOverTests {
    @Test func whatChangesWithATempoIsDoneOnceTheTempoIsSaved() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let found = SongInfo(tempoBPM: 184)
        try found.save(to: file)
        let halved = SongInfo(tempoBPM: 92, isTempoConfirmed: true)
        var savedWhenDone: SongInfo?

        // Act
        try halved.save(to: file, over: found) { savedWhenDone = SongInfo.load(from: file) }

        // Assert
        #expect(savedWhenDone == halved)
        #expect(SongInfo.load(from: file) == halved)
    }

    @Test func aTempoWhoseChangesCantBeMadeIsPutBack() throws {
        // Arrange: the journal's runs at the old tempo couldn't be moved
        struct JournalFull: Error {}
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let found = SongInfo(tempoBPM: 184, title: "Harbor Road")
        try found.save(to: file)
        let halved = SongInfo(tempoBPM: 92, isTempoConfirmed: true, title: "Harbor Road")
        var savedWhileFailing: SongInfo?

        // Act
        #expect(throws: JournalFull.self) {
            try halved.save(to: file, over: found) {
                savedWhileFailing = SongInfo.load(from: file)
                throw JournalFull()
            }
        }

        // Assert: it was saved, then put back, so the song and its runs
        // still agree
        #expect(savedWhileFailing == halved)
        #expect(SongInfo.load(from: file) == found)
    }

    @Test func aTempoThatCantBePutBackSaysItDisagreesWithItsChanges() throws {
        // Arrange: the journal's runs couldn't be moved, and by then the
        // song's folder can't be written either
        struct JournalFull: Error {}
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let file = folder.url.appending(path: "info.json")
        let found = SongInfo(tempoBPM: 184)
        try found.save(to: file)
        let halved = SongInfo(tempoBPM: 92, isTempoConfirmed: true)
        let path = folder.url.path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        }

        // Act
        #expect(throws: SongInfo.Disagreement.self) {
            try halved.save(to: file, over: found) {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o555], ofItemAtPath: path)
                throw JournalFull()
            }
        }

        // Assert: the song has the new tempo, its runs the old
        #expect(SongInfo.load(from: file) == halved)
    }
}
