import Foundation
import Library
import PracticeVocabulary
import Tabs
import Testing

/// Why a journal refused a write, in these tests.
private struct Refused: Error {}

/// Runs `body` in a fresh song folder, gone after it.
private func inSongFolder(_ body: (URL) throws -> Void) throws {
    let song = FileManager.default.temporaryDirectory.appending(path: "SongTab-\(UUID())")
    try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: song) }
    try body(song)
}

/// A Trash in these tests: a folder of its own, where an item moved
/// keeps its name.
private struct Trash {
    let folder: URL

    /// Moves `item` here, returning where it went.
    func move(_ item: URL) throws -> URL {
        let trashed = folder.appending(path: item.lastPathComponent)
        try FileManager.default.moveItem(at: item, to: trashed)
        return trashed
    }
}

/// Runs `body` in a fresh song folder with a Trash of its own, both gone
/// after it.
private func inSongFolderAndTrash(_ body: (_ song: URL, _ trash: Trash) throws -> Void) throws {
    try inSongFolder { song in
        try inSongFolder { trash in try body(song, Trash(folder: trash)) }
    }
}

/// A song's tab file beside it, named for the tab's identity: written
/// before the journal names it, and the one it replaced deleted only once
/// the journal does.
struct SongTabTests {
    private static let riff = Data(MusicXMLTests.riff.utf8)

    private static func files(in song: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: song.path).sorted()
    }

    @Test func aTabAdoptedIsWrittenUnderItsIdentityAndReadBack() throws {
        try inSongFolder { song in
            // Arrange
            let opened = try OpenedTabFile(Self.riff, named: "My Riff.musicxml")
            let tab = AdoptedTab(startSeconds: 12.5)
            var kept = false

            // Act
            try SongTab.adopt(opened, as: tab, replacing: nil, in: song) { kept = true }

            // Assert
            #expect(kept)
            #expect(try Self.files(in: song) == ["tab-\(tab.id.uuidString).musicxml"])
            #expect(try SongTab.parts(of: tab, in: song) == opened.parts)
        }
    }

    @Test func aTabAdoptedInPlaceOfAnotherDeletesTheOldFileOnceKept() throws {
        try inSongFolder { song in
            // Arrange
            let opened = try OpenedTabFile(Self.riff, named: "My Riff.musicxml")
            let old = AdoptedTab()
            try SongTab.adopt(opened, as: old, replacing: nil, in: song) {}
            let new = AdoptedTab()

            // Act
            try SongTab.adopt(opened, as: new, replacing: old, in: song) {}

            // Assert
            #expect(try Self.files(in: song) == ["tab-\(new.id.uuidString).musicxml"])
        }
    }

    @Test func aTabTheJournalWouldntKeepLeavesTheOldAsItWas() throws {
        try inSongFolder { song in
            // Arrange
            let opened = try OpenedTabFile(Self.riff, named: "My Riff.musicxml")
            let old = AdoptedTab()
            try SongTab.adopt(opened, as: old, replacing: nil, in: song) {}

            // Act & Assert
            #expect(throws: Refused.self) {
                try SongTab.adopt(opened, as: AdoptedTab(), replacing: old, in: song) {
                    throw Refused()
                }
            }
            #expect(try Self.files(in: song) == ["tab-\(old.id.uuidString).musicxml"])
        }
    }

    @Test func aFileThatIsntATabIsNeverOpened() throws {
        // Act & Assert
        #expect(throws: TabFile.Failure.unreadable) {
            try OpenedTabFile(Data("nope".utf8), named: "x.musicxml")
        }
    }

    /// The song's tab, adopted from the riff, beside the song in `song`.
    private static func adoptedTab(in song: URL) throws -> AdoptedTab {
        let tab = AdoptedTab()
        try SongTab.adopt(
            try OpenedTabFile(riff, named: "My Riff.musicxml"), as: tab, replacing: nil, in: song
        ) {}
        return tab
    }

    @Test func aTabRemovedIsForgottenThenItsFileGoesToTheTrash() throws {
        try inSongFolderAndTrash { song, trash in
            // Arrange
            let tab = try Self.adoptedTab(in: song)
            var forgotten = false

            // Act
            let removal = try SongTab.remove(tab, from: song, trash: trash.move) {
                forgotten = true
            }

            // Assert
            let name = "Removed tab-\(tab.id.uuidString).musicxml"
            #expect(forgotten)
            #expect(try Self.files(in: song) == [])
            #expect(try Self.files(in: trash.folder) == [name])
            #expect(removal == .trashed(trash.folder.appending(path: name)))
        }
    }

    @Test func aTabTheJournalWouldntForgetKeepsItsFile() throws {
        try inSongFolderAndTrash { song, trash in
            // Arrange
            let tab = try Self.adoptedTab(in: song)

            // Act & Assert
            #expect(throws: Refused.self) {
                try SongTab.remove(tab, from: song, trash: trash.move) { throw Refused() }
            }
            #expect(try SongTab.parts(of: tab, in: song).count == 1)
            #expect(try Self.files(in: trash.folder) == [])
        }
    }

    /// A Trash that won't take the file, as on a drive without one.
    private static func refusing(_ file: URL) throws -> URL { throw Refused() }

    /// Where the Trash won't take the file, it's set aside beside the
    /// song under a name Add Again doesn't read as a tab, so a song added
    /// again doesn't bring back the tab removed.
    @Test func aTabTheTrashWouldntTakeIsSetAsideWhereAddAgainDoesntLook() throws {
        try inSongFolder { song in
            // Arrange
            let tab = try Self.adoptedTab(in: song)

            // Act
            let removal = try SongTab.remove(tab, from: song, trash: Self.refusing) {}

            // Assert
            let name = "Removed tab-\(tab.id.uuidString).musicxml"
            #expect(removal == .setAside(song.appending(path: name)))
            #expect(try Self.files(in: song) == [name])
            #expect(SongTab.foundAgain(in: song) == nil)
        }
    }

    @Test func aTabSetAsideIsPutBackByUndo() throws {
        try inSongFolder { song in
            // Arrange
            let tab = try Self.adoptedTab(in: song)
            let removal = try SongTab.remove(tab, from: song, trash: Self.refusing) {}

            // Act
            let putBack = try SongTab.putBack(tab, from: removal, in: song) {}

            // Assert
            #expect(putBack == .putBack)
            #expect(try SongTab.parts(of: tab, in: song).count == 1)
            #expect(try Self.files(in: song) == ["tab-\(tab.id.uuidString).musicxml"])
        }
    }

    /// Neither the Trash nor a new name beside the song: nothing is
    /// removed, the journal still naming the tab, rather than a file Add
    /// Again would bring back.
    @Test func aTabThatCantBeTrashedNorSetAsideIsntRemoved() throws {
        try inSongFolder { song in
            // Arrange: a folder nothing can be renamed in
            let tab = try Self.adoptedTab(in: song)
            let files = FileManager.default
            try files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: song.path)
            defer { try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: song.path) }
            var forgotten = false

            // Act & Assert
            #expect(throws: (any Error).self) {
                try SongTab.remove(tab, from: song, trash: Self.refusing) { forgotten = true }
            }
            #expect(!forgotten)
            #expect(try SongTab.parts(of: tab, in: song).count == 1)
        }
    }

    /// Edit › Undo Remove Tab: the file back beside the song under its
    /// name, then named again by the journal.
    @Test func aTabPutBackReadsAsBefore() throws {
        try inSongFolderAndTrash { song, trash in
            // Arrange
            let tab = try Self.adoptedTab(in: song)
            let removal = try SongTab.remove(tab, from: song, trash: trash.move) {}
            var kept = false

            // Act
            let putBack = try SongTab.putBack(tab, from: removal, in: song) { kept = true }

            // Assert
            #expect(putBack == .putBack)
            #expect(kept)
            #expect(try SongTab.parts(of: tab, in: song).count == 1)
            #expect(try Self.files(in: trash.folder) == [])
        }
    }

    @Test func aTabTheJournalWouldntNameAgainGoesBackToTheTrash() throws {
        try inSongFolderAndTrash { song, trash in
            // Arrange
            let tab = try Self.adoptedTab(in: song)
            let removal = try SongTab.remove(tab, from: song, trash: trash.move) {}

            // Act & Assert
            #expect(throws: Refused.self) {
                try SongTab.putBack(tab, from: removal, in: song) { throw Refused() }
            }
            #expect(try Self.files(in: song) == [])
            #expect(
                try Self.files(in: trash.folder) == ["Removed tab-\(tab.id.uuidString).musicxml"])
        }
    }

    /// A Trash emptied since: nothing comes back, nor is the tab named
    /// again without its file, which the player would say it can't read.
    @Test func aTabWhoseFileLeftTheTrashDoesntComeBack() throws {
        try inSongFolderAndTrash { song, trash in
            // Arrange
            let tab = try Self.adoptedTab(in: song)
            let removal = try SongTab.remove(tab, from: song, trash: trash.move) {}
            try FileManager.default.removeItem(at: try #require(removal.file))
            var kept = false

            // Act
            let putBack = try SongTab.putBack(tab, from: removal, in: song) { kept = true }

            // Assert
            #expect(putBack == .fileGone)
            #expect(!kept)
            #expect(try Self.files(in: song) == [])
        }
    }

    @Test func aTabWhoseFileIsGoneCantBeRead() throws {
        try inSongFolder { song in
            // Act & Assert
            #expect(throws: (any Error).self) { try SongTab.parts(of: AdoptedTab(), in: song) }
        }
    }

    /// A song added again, its journal record gone, keeps the tab whose
    /// file is beside it, at the song's start, its identity the file's.
    @Test func theOneTabFileBesideASongIsFoundAgain() throws {
        try inSongFolder { song in
            // Arrange
            let opened = try OpenedTabFile(Self.riff, named: "My Riff.musicxml")
            let tab = AdoptedTab(startSeconds: 12.5, beatsPerQuarter: 2)
            try SongTab.adopt(opened, as: tab, replacing: nil, in: song) {}
            try Data("{}".utf8).write(to: song.appending(path: "tab.json"))

            // Act
            let found = SongTab.foundAgain(in: song)

            // Assert
            #expect(found == AdoptedTab(id: tab.id))
        }
    }

    /// Two tab files beside a song, one left over from a switch, can't
    /// say which was the song's, so neither is kept; nor is a file named
    /// like a tab's for no identity.
    @Test(arguments: [
        ["tab-\(UUID().uuidString).gp", "tab-\(UUID().uuidString).musicxml"],
        ["tab-my riff.gp"], [String](),
    ])
    func noTabIsFoundAgainBesideASongWithoutExactlyOne(_ names: [String]) throws {
        try inSongFolder { song in
            // Arrange
            for name in names { try Self.riff.write(to: song.appending(path: name)) }

            // Act
            let found = SongTab.foundAgain(in: song)

            // Assert
            #expect(found == nil)
        }
    }
}

/// The part of the song's tab chosen to show, kept beside the song for
/// the tab it was chosen from.
struct ChosenTabPartTests {
    @Test func aPartChosenIsReadForItsTabAlone() throws {
        try inSongFolder { song in
            // Arrange
            let (chosenFrom, adoptedSince) = (UUID(), UUID())

            // Act
            try ChosenTabPart(1, of: chosenFrom).save(to: song)

            // Assert
            let read = try ChosenTabPart.load(from: song)
            #expect(read?.part(of: chosenFrom) == 1)
            #expect(read?.part(of: adoptedSince) == 0)
        }
    }

    @Test func noPartChosenReadsAsNone() throws {
        try inSongFolder { song in
            // Act
            let read = try ChosenTabPart.load(from: song)

            // Assert
            #expect(read == nil)
        }
    }

    @Test func aDamagedChoiceIsSetAsideAndSaid() throws {
        try inSongFolder { song in
            // Arrange
            try Data("{not json".utf8).write(to: ChosenTabPart.url(in: song))

            // Act & Assert
            #expect(throws: SongFile.Failure.damaged(setAside: "tab.damaged.json")) {
                try ChosenTabPart.load(from: song)
            }
        }
    }
}
