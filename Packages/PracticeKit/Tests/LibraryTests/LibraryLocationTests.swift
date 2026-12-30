import Foundation
import Library
import Testing

struct LibraryLocationTests {
    @Test func standardLibraryLivesInPracticeKitUnderMusic() {
        // Arrange
        let music = URL(filePath: "/Users/someone/Music", directoryHint: .isDirectory)

        // Act
        let location = LibraryLocation.standard(musicFolder: music)

        // Assert
        #expect(location.folder.path(percentEncoded: false) == "/Users/someone/Music/PracticeKit/")
    }

    @Test func aDebugBuildsLibraryIsItsOwn() {
        // Arrange: a build being worked on, beside the person's own
        let music = URL(filePath: "/Users/someone/Music", directoryHint: .isDirectory)

        // Act
        let location = LibraryLocation.standard(musicFolder: music, build: .debug)

        // Assert: never the person's songs
        #expect(
            location.folder.path(percentEncoded: false)
                == "/Users/someone/Music/PracticeKit Debug/")
    }

    @Test func explicitFolderIsStandardized() {
        // Arrange
        let messy = URL(filePath: "/Volumes/Audio/./Songs/../Practice", directoryHint: .isDirectory)

        // Act
        let location = LibraryLocation(folder: messy)

        // Assert
        #expect(location.folder.path(percentEncoded: false) == "/Volumes/Audio/Practice/")
    }

    @Test func prepareCreatesMissingFolder() throws {
        // Arrange
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let location = LibraryLocation.standard(musicFolder: root)

        // Act
        try location.prepare()

        // Assert
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(
            atPath: location.folder.path(percentEncoded: false), isDirectory: &isDirectory)
        #expect(exists && isDirectory.boolValue)
    }

    @Test func theSpaceFreeIsMeasuredAboveALibraryNotYetMade() async {
        // Arrange: neither the Music folder nor the library is there yet
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let location = LibraryLocation.standard(musicFolder: root)

        // Act
        let free = await location.freeBytes()

        // Assert
        #expect((free ?? 0) > 0)
    }

    @Test func aLibraryOnTheStartupDiskHasATrash() async throws {
        // Arrange: a library not yet made
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        // Act
        let hasTrash = await LibraryLocation(folder: folder.url.appending(path: "Library"))
            .hasTrash()

        // Assert
        #expect(hasTrash)
    }

    /// Whether another folder is on the library's disk, as the separator's
    /// download counts against the library's free space only there.
    @Test func aFolderIsOnTheLibraryDiskOnlyWhenItIs() async throws {
        // Arrange: a library not made yet, beside a folder that is
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let library = LibraryLocation(folder: folder.url.appending(path: "Library/PracticeKit"))
        let beside = folder.url.appending(path: "Models", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: beside, withIntermediateDirectories: true)

        // Act
        let shares = (
            await library.isOnTheDisk(of: beside),
            await library.isOnTheDisk(of: URL(filePath: "/dev", directoryHint: .isDirectory))
        )

        // Assert: the devices' disk is another
        #expect(shares == (true, false))
    }

    /// A library on the Mac's startup disk, made or not, is on the disk
    /// Storage settings shows, whose space the Mac frees there.
    @Test func aLibraryOnTheMacsOwnDiskIsOnTheStartupDisk() async throws {
        // Arrange: a library not made yet
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let library = LibraryLocation(folder: folder.url.appending(path: "Library/PracticeKit"))

        // Act
        let disk = await library.disk()

        // Assert
        #expect(disk == .startup)
    }

    /// A library on another disk is on a disk whose space Storage
    /// settings frees none of: its name, as Finder gives it, and its top
    /// folder, which Finder opens.
    /// The drive a library is on is named by its folder's path alone,
    /// never by asking the drive, which may be the one that won't
    /// answer: a drive's name under `/Volumes`, none on the Mac's own.
    @Test(
        arguments: [
            ("/Volumes/Backup Drive/PracticeKit", "Backup Drive"), ("/Volumes/Guitar", "Guitar"),
            ("/Users/me/Music/PracticeKit", nil), ("/Volumes", nil),
        ] as [(String, String?)])
    func theDriveALibraryIsOnIsNamedByItsPath(folder: String, drive: String?) {
        // Arrange
        let library = LibraryLocation(folder: URL(filePath: folder, directoryHint: .isDirectory))

        // Act
        let named = library.driveName

        // Assert
        #expect(named == drive)
    }

    @Test func aLibraryOnAnotherDiskIsOnThatDisk() async {
        // Arrange: on the devices' disk, which isn't the startup disk
        let library = LibraryLocation(
            folder: URL(filePath: "/dev/PracticeKit", directoryHint: .isDirectory))

        // Act
        let disk = await library.disk()

        // Assert
        #expect(
            disk == .other(named: "dev", at: URL(filePath: "/dev", directoryHint: .isDirectory)))
    }

    /// Show in Finder selects a library folder there, in the one holding
    /// it, and for one that isn't, as on a drive disconnected, opens the
    /// nearest folder above it that is, so what it holds shows, the
    /// library missing from it, never nothing.
    @Test func showInFinderSelectsTheLibraryOrOpensTheNearestFolderThere() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let there = LibraryLocation(folder: folder.url.appending(path: "Library"))
        try there.prepare()
        let gone = LibraryLocation(folder: folder.url.appending(path: "Drive/PracticeKit"))

        // Act
        let shown = (there.inFinder, gone.inFinder)

        // Assert
        guard case .select(let selected) = shown.0, case .open(let opened) = shown.1 else {
            Issue.record("selected \(shown.0), opened \(shown.1)")
            return
        }
        #expect(Self.place(selected) == Self.place(there.folder))
        #expect(Self.place(opened) == Self.place(folder.url))
    }

    /// A library folder that isn't there is said by why, as far as the
    /// Mac can tell, with what to do: the drive that holds it not
    /// connected, or the folder gone from the one that held it, each by
    /// name; one there needs nothing said.
    @Test func aLibraryFolderNotThereIsSaidByWhy() async throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let music = folder.url.appending(path: "Music", directoryHint: .isDirectory)
        let there = LibraryLocation(folder: music.appending(path: "There"))
        try there.prepare()
        let moved = LibraryLocation(folder: music.appending(path: "PracticeKit"))
        let movedAbove = LibraryLocation(folder: music.appending(path: "Lessons/PracticeKit"))
        let unplugged = LibraryLocation(
            folder: URL(filePath: "/Volumes/Guitar Never Connected/PracticeKit"))

        // Act
        let said = (
            await there.whyNotThere(), await moved.whyNotThere(),
            await movedAbove.whyNotThere(), await unplugged.whyNotThere()
        )

        // Assert
        #expect(said.0 == nil)
        #expect(
            said.1
                == "There's no “PracticeKit” folder in “Music” any more. If you moved or renamed "
                + "it, click Choose… and choose it where it is now.")
        #expect(
            said.2
                == "There's no “Lessons” folder in “Music” any more, which held your library. If "
                + "you moved or renamed it, click Choose… and choose the “PracticeKit” folder "
                + "inside it.")
        #expect(
            said.3
                == "The drive “Guitar Never Connected”, which holds your library, isn't "
                + "connected. Connect it, then click Try Again.")
    }

    /// `url`'s path, without the slash a folder's may end in.
    private static func place(_ url: URL) -> String {
        let path = url.standardizedFileURL.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
