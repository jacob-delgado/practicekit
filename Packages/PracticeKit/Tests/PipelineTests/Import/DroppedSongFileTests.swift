import Foundation
import Pipeline
import Synchronization
import Testing
import UniformTypeIdentifiers

/// A song's file dropped on a window, offered as a drag offers it: where
/// it is, as Finder's are, or lent only for the drop, as Mail lends an
/// attachment. One at a time, as removing the copies removes every
/// test's.
@Suite(.serialized)
struct DroppedSongFileTests {
    private static let sound = Data("a song's sound".utf8)

    /// A song's file named `name` in a fresh folder of the test's own.
    private static func song(named name: String = "Song One.wav") throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "DroppedSongFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let song = folder.appending(path: name)
        try sound.write(to: song)
        return song
    }

    /// An item that lends a copy of its song's file as a drop's item
    /// provider documents it: deleted as the handler it is lent to
    /// returns, never a moment later.
    private struct LentUntilTheHandlerReturns: DroppedItem {
        let song: URL
        var registeredContentTypes: [UTType] { [.wav] }
        var suggestedName: String? { song.deletingPathExtension().lastPathComponent }

        func loadFileRepresentation(
            for contentType: UTType, openInPlace: Bool,
            completionHandler: @escaping @Sendable (URL?, Bool, (any Error)?) -> Void
        ) -> Progress {
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "DroppedSongFileTests-lent-\(UUID().uuidString)")
            let lent = folder.appending(path: song.lastPathComponent)
            do {
                try FileManager.default.createDirectory(
                    at: folder, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: song, to: lent)
            } catch {
                completionHandler(nil, false, error)
                return Progress(totalUnitCount: 1)
            }
            completionHandler(lent, false, nil)
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                Issue.record(error, "the lent file outlived its handler")
            }
            return Progress(totalUnitCount: 1)
        }
    }

    /// An item that answers only when told, as a slow source answers
    /// after the items dropped after it, with its song where it is.
    private final class AnswersWhenTold: DroppedItem, Sendable {
        private let song: URL
        private let handler = Mutex<(@Sendable (URL?, Bool, (any Error)?) -> Void)?>(nil)
        var registeredContentTypes: [UTType] { [.wav] }
        var suggestedName: String? { nil }

        init(song: URL) { self.song = song }

        func loadFileRepresentation(
            for contentType: UTType, openInPlace: Bool,
            completionHandler: @escaping @Sendable (URL?, Bool, (any Error)?) -> Void
        ) -> Progress {
            handler.withLock { $0 = completionHandler }
            return Progress(totalUnitCount: 1)
        }

        /// Answers, now.
        func answer() {
            let answering = handler.withLock { $0 }
            answering?(song, true, nil)
        }
    }

    /// An item that lends a file that isn't there, as a source may whose
    /// file went as it was lent, so its copy fails.
    private struct LentGone: DroppedItem {
        let suggestedName: String?
        var registeredContentTypes: [UTType] { [.wav] }

        func loadFileRepresentation(
            for contentType: UTType, openInPlace: Bool,
            completionHandler: @escaping @Sendable (URL?, Bool, (any Error)?) -> Void
        ) -> Progress {
            let gone = FileManager.default.temporaryDirectory
                .appending(path: "DroppedSongFileTests-gone-\(UUID().uuidString)/Gone.wav")
            completionHandler(gone, false, nil)
            return Progress(totalUnitCount: 1)
        }
    }

    /// An item whose source fails to give its file, as an app may fail to
    /// write a file it promised, with `error`.
    private struct NeverGiven: DroppedItem {
        struct SourceFailed: Error {}
        let suggestedName: String?
        var error: any Error = SourceFailed()
        var registeredContentTypes: [UTType] { [.mpeg4Audio] }

        func loadFileRepresentation(
            for contentType: UTType, openInPlace: Bool,
            completionHandler: @escaping @Sendable (URL?, Bool, (any Error)?) -> Void
        ) -> Progress {
            completionHandler(nil, false, error)
            return Progress(totalUnitCount: 1)
        }
    }

    /// The ways a disk too full for a copy fails: as Foundation says it,
    /// as the system call says it, and the system call's beneath
    /// Foundation's.
    private static let noRoom: [any Error & Sendable] = [
        CocoaError(.fileWriteOutOfSpace), POSIXError(.ENOSPC),
        NSError(
            domain: NSCocoaErrorDomain, code: CocoaError.fileWriteUnknown.rawValue,
            userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC)]),
    ]

    @Test func aFileOpenedWhereItIsIsImportedFromThere() async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        let provider = NSItemProvider(contentsOf: song, contentType: .wav, openInPlace: true)

        // Act
        let taken = await DroppedSongFile.reading([provider]).taken()

        // Assert
        #expect(taken.files.map(\.url.standardizedFileURL) == [song.standardizedFileURL])
        #expect(taken.notice == nil)
    }

    /// Asked again, a drop gives the songs it gave, never waiting for
    /// reads it has given already: a wait that would never end, which
    /// the limit ends, allowing for the whole target's run.
    @Test(.timeLimit(.minutes(5)))
    func askedAgainADropGivesTheSameSongs() async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        let provider = NSItemProvider(contentsOf: song, contentType: .wav, openInPlace: true)
        let songs = DroppedSongFile.reading([provider])
        let first = await songs.taken()

        // Act
        let again = await songs.taken()

        // Assert
        #expect(!again.files.isEmpty)
        #expect(again.files.map(\.url) == first.files.map(\.url))
    }

    /// A file lent only for the drop is gone moments after, before Import
    /// reads it, so it is copied, named as it was: the app's own copy,
    /// which goes only as the app quits. When the lent file goes is the
    /// system's, so a lent file gone as its handler returns is the next
    /// test's.
    @Test func aFileLentOnlyForTheDropIsCopiedForImportToRead() async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        defer { try? DroppedSongFile.removeCopies() }
        let provider = NSItemProvider(contentsOf: song, contentType: .wav, openInPlace: false)

        // Act: drop it
        let taken = await DroppedSongFile.reading([provider]).taken()

        // Assert: copied, named as it was, into the app's own folder, not
        // the lent file handed on, which the system may remove at any time
        let dropped = try #require(taken.files.first)
        #expect(dropped.url.lastPathComponent == "Song One.wav")
        #expect(FileManager.default.contents(atPath: dropped.url.path) == Self.sound)
        let copies = DroppedSongFile.copies.standardizedFileURL.path + "/"
        #expect(dropped.url.standardizedFileURL.path.hasPrefix(copies))

        // Act: the app quits
        try DroppedSongFile.removeCopies()

        // Assert: the copy gone with the app's
        #expect(!FileManager.default.fileExists(atPath: dropped.url.path))
    }

    /// The lent file is copied while it is lent, however soon after it
    /// goes: on a loaded Mac, a copy made a few milliseconds late found it
    /// gone, and the song was left out of the drop.
    @Test func aFileLentOnlyUntilItsHandlerReturnsIsCopiedInTime() async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        defer { try? DroppedSongFile.removeCopies() }

        // Act
        let taken = await DroppedSongFile.reading([LentUntilTheHandlerReturns(song: song)]).taken()

        // Assert
        #expect(taken.notice == nil)
        let dropped = try #require(taken.files.first)
        #expect(FileManager.default.contents(atPath: dropped.url.path) == Self.sound)
    }

    /// A song whose file the drop couldn't give is named, with what to do,
    /// and the rest are taken in the drop's order.
    @Test func aSongTheDropCouldNotGiveIsNamedAndTheRestAreTaken() async throws {
        // Arrange
        let first = try Self.song(named: "First.wav")
        let last = try Self.song(named: "Last.wav")
        defer { try? FileManager.default.removeItem(at: first.deletingLastPathComponent()) }
        defer { try? FileManager.default.removeItem(at: last.deletingLastPathComponent()) }
        defer { try? DroppedSongFile.removeCopies() }
        let items: [any DroppedItem] = [
            LentUntilTheHandlerReturns(song: first), NeverGiven(suggestedName: "Voice Memo"),
            LentUntilTheHandlerReturns(song: last),
        ]

        // Act
        let taken = await DroppedSongFile.reading(items).taken()

        // Assert
        #expect(taken.files.map(\.url.lastPathComponent) == ["First.wav", "Last.wav"])
        #expect(
            taken.notice
                == "“Voice Memo” couldn't be read from the drop. "
                + "Save it to a folder first, then drop it from there.")
    }

    /// A song lent for the drop that the disk has no room to copy is
    /// named by its source's name, with a way on that a full disk allows:
    /// saving it to a folder first would fail too.
    @Test(arguments: noRoom)
    func aSongThereIsNoRoomToCopyIsToldToFreeUpSpace(error: any Error & Sendable) async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        defer { try? DroppedSongFile.removeCopies() }

        // Act
        let taken = await DroppedSongFile.reading(
            [LentUntilTheHandlerReturns(song: song)], copying: { _, _ in throw error }
        ).taken()

        // Assert
        #expect(taken.files.isEmpty)
        #expect(
            taken.notice
                == "There isn't room on this Mac for “Song One”. "
                + "Free up some space, then drop it again.")
    }

    /// A source that couldn't give its file for want of room is told
    /// apart from one that failed otherwise, each with its own way on.
    @Test func songsNotReadForDifferentReasonsAreEachToldTheirWayOn() async {
        // Arrange
        let items: [any DroppedItem] = [
            NeverGiven(suggestedName: "Big Memo", error: CocoaError(.fileWriteOutOfSpace)),
            NeverGiven(suggestedName: "Voice Memo"),
            NeverGiven(suggestedName: "Long Memo", error: POSIXError(.ENOSPC)),
        ]

        // Act
        let taken = await DroppedSongFile.reading(items).taken()

        // Assert
        #expect(
            taken.notice
                == "“Voice Memo” couldn't be read from the drop. Save it to a folder first, "
                + "then drop it from there. There isn't room on this Mac for “Big Memo” and "
                + "“Long Memo”. Free up some space, then drop them again.")
    }

    /// A copy that fails leaves nothing of itself among the copies, and
    /// its song is named as its source names it, with what to do.
    @Test func aCopyThatFailsLeavesNothingBehind() async throws {
        // Arrange: a song copied, which shows where copies go
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        defer { try? DroppedSongFile.removeCopies() }
        let copied = try #require(
            await DroppedSongFile.reading([LentUntilTheHandlerReturns(song: song)]).taken()
                .files.first)
        let copies = copied.url.deletingLastPathComponent().deletingLastPathComponent()

        // Act
        let taken = await DroppedSongFile.reading([LentGone(suggestedName: "Gone Song")]).taken()

        // Assert
        #expect(
            taken.notice
                == "“Gone Song” couldn't be read from the drop. "
                + "Save it to a folder first, then drop it from there.")
        let left = try FileManager.default.contentsOfDirectory(
            at: copies, includingPropertiesForKeys: nil)
        let copiedSongsFolder = copied.url.deletingLastPathComponent().lastPathComponent
        #expect(left.map(\.lastPathComponent) == [copiedSongsFolder], "only the song copied")
    }

    /// The songs are taken in the drop's order, however their sources
    /// answer: here the first answers last.
    @Test func songsAreTakenInTheDropsOrderWhateverOrderTheyAnswerIn() async throws {
        // Arrange
        let first = try Self.song(named: "First.wav")
        let last = try Self.song(named: "Last.wav")
        defer { try? FileManager.default.removeItem(at: first.deletingLastPathComponent()) }
        defer { try? FileManager.default.removeItem(at: last.deletingLastPathComponent()) }
        defer { try? DroppedSongFile.removeCopies() }
        let slow = AnswersWhenTold(song: first)
        let songs = DroppedSongFile.reading([slow, LentUntilTheHandlerReturns(song: last)])

        // Act: the first answers once the last has
        slow.answer()
        let taken = await songs.taken()

        // Assert
        #expect(taken.files.map(\.url.lastPathComponent) == ["First.wav", "Last.wav"])
    }

    /// Songs not read are named together, and one with no name is "a
    /// song".
    @Test func severalSongsNotReadAreNamedTogether() async {
        // Arrange
        let items: [any DroppedItem] = [
            NeverGiven(suggestedName: nil), NeverGiven(suggestedName: "Demo"),
        ]

        // Act
        let taken = await DroppedSongFile.reading(items).taken()

        // Assert
        #expect(taken.files.isEmpty)
        #expect(
            taken.notice
                == "A song and “Demo” couldn't be read from the drop. "
                + "Save them to a folder first, then drop them from there.")
    }

    /// A drop of a document, a picture or a link offers no song's file,
    /// so the window doesn't take it.
    @Test func aDropOfNoSongsFileIsNotTaken() throws {
        // Arrange
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "DroppedSongFileTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let notes = folder.appending(path: "Notes.txt")
        try Data("notes".utf8).write(to: notes)
        let provider = NSItemProvider(contentsOf: notes, contentType: .plainText, openInPlace: true)

        // Act
        let songs = DroppedSongFile.reading([provider])

        // Assert
        #expect(songs.isEmpty)
    }

    /// The app removes the copies as it quits, as nothing reads them
    /// after; never the song's own file.
    @Test func removingTheCopiesLeavesTheSongsOwnFile() async throws {
        // Arrange
        let song = try Self.song()
        defer { try? FileManager.default.removeItem(at: song.deletingLastPathComponent()) }
        let provider = NSItemProvider(contentsOf: song, contentType: .wav, openInPlace: false)
        let dropped = try #require(await DroppedSongFile.reading([provider]).taken().files.first)

        // Act
        try DroppedSongFile.removeCopies()

        // Assert
        #expect(!FileManager.default.fileExists(atPath: dropped.url.path))
        #expect(FileManager.default.fileExists(atPath: song.path))
    }
}
