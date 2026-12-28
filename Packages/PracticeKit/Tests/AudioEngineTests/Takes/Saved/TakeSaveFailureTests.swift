import AudioEngine
import Foundation
import Library
import Testing

/// Why a take wasn't saved, or deleted, from what its files threw, with
/// the folder that can't be changed or the drive that's full, so what's
/// said names it.
struct TakeSaveFailureTests {
    private static let sam = UUID()
    private static let take = Take(samples: [0, 0.5, 0], sourceStart: 0, speed: 1)

    @Test func aTakeSavedAfterItsLibraryWentFailsAsTheLibraryGone() throws {
        // Arrange: the library's songs are gone, as on a drive disconnected
        let library = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaveFailure-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: library) }
        let song = library.appending(path: "Songs/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        try FileManager.default.removeItem(at: library.appending(path: "Songs"))

        // Act
        #expect(throws: LibraryProblems.TakeFolderFailure.libraryGone) {
            _ = try TakeFiles.save(Self.take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        }

        // Assert: nothing made where the library was
        #expect(!FileManager.default.fileExists(atPath: song.path(percentEncoded: false)))
    }

    /// A takes folder that can't be changed is the one named and shown.
    @Test func aTakeSavedIntoALockedTakesFolderNamesIt() throws {
        // Arrange
        let song = try LockedSong(locking: .takes)
        defer { song.remove() }

        // Act & Assert
        #expect(throws: LibraryProblems.TakeFolderFailure.notAllowed(folder: song.takes)) {
            _ = try TakeFiles.save(
                Self.take, recordedBy: Self.sam, in: song.folder, sampleRate: 44_100)
        }
    }

    /// Before the song has a takes folder, the song's own is the one
    /// that can't be changed.
    @Test func aTakeSavedIntoALockedSongFolderNamesTheSongs() throws {
        // Arrange
        let song = try LockedSong(locking: .song)
        defer { song.remove() }

        // Act & Assert
        #expect(throws: LibraryProblems.TakeFolderFailure.notAllowed(folder: song.folder)) {
            _ = try TakeFiles.save(
                Self.take, recordedBy: Self.sam, in: song.folder, sampleRate: 44_100)
        }
    }

    /// A take whose recording can't be moved to the Trash names its
    /// song's takes folder, which holds each person's.
    @Test func aTakeDeletedFromALockedFolderNamesTheTakesFolder() throws {
        // Arrange
        let song = try LockedSong(locking: .person(Self.sam), saving: Self.take)
        defer { song.remove() }

        // Act & Assert
        #expect(throws: LibraryProblems.TakeFolderFailure.notAllowed(folder: song.takes)) {
            try TakeFiles.trash(
                Self.take.id, recordedBy: Self.sam, in: song.folder,
                by: { item in
                    let bin = FileManager.default.temporaryDirectory.appending(
                        path: "Trash-\(UUID().uuidString)")
                    try FileManager.default.moveItem(at: item, to: bin)
                    return bin
                })
        }
    }

    /// A full drive is the one the song is on, here the Mac's own.
    @Test(arguments: [
        (CocoaError(.fileWriteOutOfSpace) as any Error, Failure.diskFull(.startup)),
        (NSError(domain: NSOSStatusErrorDomain, code: -34), Failure.diskFull(.startup)),
        (CocoaError(.fileReadUnknown), Failure.other),
    ])
    func aFailureIsNamedByWhatItsFilesThrew(
        thrown: any Error, failure: LibraryProblems.TakeFolderFailure
    ) throws {
        // Arrange
        let song = try LockedSong(locking: .nothing)
        defer { song.remove() }

        // Act
        let named = TakeFiles.failure(of: thrown, in: song.folder)

        // Assert
        #expect(named == failure)
    }
}

private typealias Failure = LibraryProblems.TakeFolderFailure

/// A song's folder in a temporary library, with the folder `locking`
/// made read-only.
private struct LockedSong {
    enum Locked {
        case nothing
        case song
        case takes
        case person(UUID)
    }

    let library: URL
    let folder: URL
    let takes: URL
    private let locked: URL?

    init(locking: Locked, saving take: Take? = nil) throws {
        library = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaveFailure-\(UUID().uuidString)", directoryHint: .isDirectory)
        folder = library.appending(path: "Songs/A", directoryHint: .isDirectory)
        takes = folder.appending(path: "takes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if locking != .song {
            try FileManager.default.createDirectory(at: takes, withIntermediateDirectories: false)
        }
        if case .person(let person) = locking, let take {
            _ = try TakeFiles.save(take, recordedBy: person, in: folder, sampleRate: 44_100)
        }
        locked =
            switch locking {
            case .nothing: nil
            case .song: folder
            case .takes: takes
            case .person(let person): TakeFiles.folder(recordedBy: person, in: folder)
            }
        if let locked {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o555], ofItemAtPath: locked.path(percentEncoded: false))
        }
    }

    func remove() {
        do {
            if let locked {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: locked.path(percentEncoded: false))
            }
            try FileManager.default.removeItem(at: library)
        } catch {
            Issue.record(error, "The temporary library wasn't removed")
        }
    }
}

extension LockedSong.Locked: Equatable {}
