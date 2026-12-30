import Foundation
import Library
import Pipeline
import Testing

/// Copy Mixes To… onto a disk that can't refuse a name taken in the same
/// step as the move, as a USB stick's exFAT can't: the copy checks first,
/// and still copies every mix and never replaces what is there. On a real
/// exFAT disk image made here, so it runs only when `DISK_IMAGE_TESTS` is
/// 1, as `just test-disk-images` sets it; one image at a time, as hdiutil
/// fails some made at once.
@MainActor
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["DISK_IMAGE_TESTS"] == "1"),
    .serialized)
struct MixesCopyExFATTests {
    private typealias Fixture = MixesCopyFixture

    @Test func everyMixIsCopiedOntoTheDisk() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let disk = try ExFATDisk()
        defer { await disk.detach() }
        try #require(try !disk.refusesATakenNameAsItMoves)
        let songs = try ["Harbor Road", "Night Drive"].map { try Fixture.song($0, in: workspace) }
        let runner = try await Fixture.exported(songs, in: workspace)
        let chosen = try disk.chosenFolder()

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert: each the same as its mix, and no working file left
        #expect(
            try Fixture.copied(runner).summary
                == "Copied \(2 * Fixture.mixesEach) mixes into “Practice Mixes”.")
        for song in songs {
            let mixes = SongFolder.mixes(in: song.folder)
            let copies = chosen.appending(path: song.name)
            #expect(try Fixture.names(in: copies) == Fixture.names(in: mixes))
            for name in try Fixture.names(in: mixes) {
                #expect(
                    try Data(contentsOf: copies.appending(path: name))
                        == Data(contentsOf: mixes.appending(path: name)))
            }
        }
    }

    @Test func aFileOfAMixsNameThereIsKeptAndTheMixCopiedBeside() async throws {
        // Arrange: the person's file under the first mix's name
        let workspace = try Workspace()
        defer { workspace.remove() }
        let disk = try ExFATDisk()
        defer { await disk.detach() }
        try #require(try !disk.refusesATakenNameAsItMoves)
        let song = try Fixture.song("Harbor Road", in: workspace)
        let other = try Fixture.song("Night Drive", in: workspace)
        let runner = try await Fixture.exported([song, other], in: workspace)
        let mixes = SongFolder.mixes(in: song.folder)
        let first = try #require(try Fixture.names(in: mixes).first)
        let copies = try disk.chosenFolder().appending(path: "Harbor Road")
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        try Data("for the band".utf8).write(to: copies.appending(path: first))

        // Act
        try await runner.copyMixes(into: copies.deletingLastPathComponent()).value

        // Assert
        let mix = mixes.appending(path: first)
        let numbered = "\(mix.deletingPathExtension().lastPathComponent) 2.\(mix.pathExtension)"
        #expect(try Data(contentsOf: copies.appending(path: first)) == Data("for the band".utf8))
        #expect(try Data(contentsOf: copies.appending(path: numbered)) == Data(contentsOf: mix))
        #expect(try Fixture.names(in: copies).count == Fixture.mixesEach + 1)
    }
}

/// A small exFAT disk image, attached out of sight in a temporary folder.
@MainActor
private struct ExFATDisk {
    /// A command that failed.
    struct Failure: Error {
        let arguments: [String]
        let status: Int32
    }

    /// Where the disk is attached.
    let folder: URL
    private let work: URL
    /// The image's own disk (`/dev/diskN`), which a detach names.
    private let device: String

    /// A new 40 MB disk, attached; nothing left behind if it can't be.
    init() throws {
        work = FileManager.default.temporaryDirectory
            .appending(path: "MixesCopyExFATTests-\(UUID().uuidString)")
        folder = work.appending(path: "Disk")
        let image = work.appending(path: "Disk.dmg").path(percentEncoded: false)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try Self.hdiutil(
                "create", "-quiet", "-size", "40m", "-fs", "ExFAT", "-volname", "PKSTICK", image)
            device = try Self.disk(
                attachedBy: Self.hdiutil(
                    "attach", "-plist", "-nobrowse", "-mountpoint",
                    folder.path(percentEncoded: false), image))
        } catch {
            try FileManager.default.removeItem(at: work)
            throw error
        }
    }

    /// Whether the disk refuses, in the move itself, a name already taken
    /// (`RENAME_EXCL`), which exFAT doesn't.
    var refusesATakenNameAsItMoves: Bool {
        get throws {
            try folder.resourceValues(forKeys: [.volumeSupportsExclusiveRenamingKey])
                .volumeSupportsExclusiveRenaming ?? false
        }
    }

    /// The person's folder to copy into, made on the disk.
    func chosenFolder() throws -> URL {
        let chosen = folder.appending(path: "Practice Mixes")
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        return chosen
    }

    /// Detaches the disk and removes it.
    func detach() async {
        do {
            try await Self.detaching(device)
            try FileManager.default.removeItem(at: work)
        } catch {
            Issue.record(error, "The disk image stayed at \(work.path(percentEncoded: false))")
        }
    }

    /// Detaches `device`, again while hdiutil finds it busy (status 16):
    /// a moment after a test, something can still hold the disk, even
    /// for a forced detach, as it has the full disk's image on CI. That
    /// detach unmounts the volume before it finds the disk busy, so
    /// where the volume was mounted names nothing to detach again
    /// (status 1); the disk does.
    private static func detaching(_ device: String) async throws {
        var attemptsLeft = 5
        while true {
            do {
                try hdiutil("detach", "-quiet", "-force", device)
                return
            } catch let failure as Failure where failure.status == busy && attemptsLeft > 1 {
                attemptsLeft -= 1
                try await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// hdiutil's status for a disk in use (`EBUSY`).
    private static let busy: Int32 = 16

    /// The image's own disk, of those an attach's `plist` names: the one
    /// its partition map is on, an MBR's (`FDisk_partition_scheme`) for
    /// exFAT.
    private static func disk(attachedBy plist: Data) throws -> String {
        let attached = try PropertyListDecoder().decode(Attached.self, from: plist)
        guard
            let disk = attached.entities.first(where: {
                $0.contentHint?.hasSuffix("_partition_scheme") == true
            })
        else { throw NoDisk() }
        return disk.device
    }

    /// Runs hdiutil with `arguments`, and returns what it printed.
    @discardableResult
    private static func hdiutil(_ arguments: String...) throws -> Data {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let printed = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure(arguments: arguments, status: process.terminationStatus)
        }
        return printed
    }

    /// An attach that named no disk with a partition map.
    struct NoDisk: Error {}
}

/// What `hdiutil attach -plist` says it attached.
private struct Attached: Decodable {
    /// A disk, a partition or a volume.
    struct Entity: Decodable {
        let device: String
        let contentHint: String?

        enum CodingKeys: String, CodingKey {
            case device = "dev-entry"
            case contentHint = "content-hint"
        }
    }

    let entities: [Entity]

    enum CodingKeys: String, CodingKey {
        case entities = "system-entities"
    }
}
