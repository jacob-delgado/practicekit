import Foundation
import Journal
import Testing

/// A journal on a disk that fills up: a save fails, the journal closes and
/// refuses every write, and once there is room a journal opened afresh
/// holds what was saved and nothing of the write that failed; a full disk
/// refuses to open one. On a real disk image made and filled here, so it
/// runs only when `DISK_IMAGE_TESTS` is 1, as `just test-disk-images`
/// sets it. The image is larger than the room an open asks for (100 MB),
/// so the journal opens before it fills; one image at a time, as hdiutil
/// fails some made at once.
@MainActor
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["DISK_IMAGE_TESTS"] == "1"),
    .serialized)
struct FullDiskTests {
    @Test func aJournalOnAFullDiskClosesAndOpensAfreshWithoutWhatFailed() async throws {
        // Arrange: Ana saved on a small disk, then the disk filled up
        let disk = try DiskImage(megabytes: Self.megabytes)
        defer { await disk.detach() }
        let folder = disk.folder.appending(path: "Journal", directoryHint: .isDirectory)
        let journal = try Journal(storage: .folder(folder))
        try journal.addPerson(named: "Ana", role: .student)
        let filler = try disk.fill()

        // Act: people added until a save fails
        var saved = ["Ana"]
        var failure: (any Error)?
        for index in 0..<300 where failure == nil {
            let name = "Person \(index)"
            do {
                try journal.addPerson(named: name, role: .student)
                saved.append(name)
            } catch {
                failure = error
            }
        }
        try FileManager.default.removeItem(at: filler)

        // Assert: closed, refusing a write even with room again; opened
        // afresh, only what was saved
        #expect(failure as? Journal.Failure == .closed)
        #expect(throws: Journal.Failure.closed) {
            try journal.addPerson(named: "Cy", role: .student)
        }
        #expect(try Journal(storage: .folder(folder)).people().map(\.name) == saved)
    }

    @Test func aFullDiskRefusesToOpenAJournal() async throws {
        // Arrange: Ana's journal, on a disk that filled up since
        let disk = try DiskImage(megabytes: Self.megabytes)
        defer { await disk.detach() }
        let folder = disk.folder.appending(path: "Journal", directoryHint: .isDirectory)
        try Journal(storage: .folder(folder)).addPerson(named: "Ana", role: .student)
        _ = try disk.fill()

        // Act & Assert
        #expect(throws: Journal.OpenFailure.unavailable(.full)) {
            try Journal(storage: .folder(folder))
        }
        #expect(Journal.whyUnavailable(in: folder) == .full)
    }

    @Test func aNewJournalWithoutRoomPutsBackTheOneSetAside() async throws {
        // Arrange: a file where the journal goes, on a disk with 10 MB free
        let disk = try DiskImage(megabytes: Self.megabytes)
        defer { await disk.detach() }
        let folder = disk.folder.appending(path: "Journal")
        try Data("in the way".utf8).write(to: folder)
        _ = try disk.fill(leavingMegabytes: 10)

        // Act & Assert
        #expect(throws: Journal.OpenFailure.unavailable(.full)) {
            try Journal.startingNew(in: folder)
        }
        #expect(try Data(contentsOf: folder) == Data("in the way".utf8))
        let names = try FileManager.default.contentsOfDirectory(
            atPath: disk.folder.path(percentEncoded: false))
        #expect(!names.contains { $0.contains("aside") })
    }

    /// Room for an open (100 MB) and the image's own, and little more.
    private static let megabytes = 140
}

/// A small disk image, attached out of sight in a temporary folder.
@MainActor
private struct DiskImage {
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

    /// A new disk of `megabytes`, attached.
    init(megabytes: Int) throws {
        work = FileManager.default.temporaryDirectory
            .appending(path: "FullDiskTests-\(UUID().uuidString)")
        folder = work.appending(path: "Disk")
        let image = work.appending(path: "Disk.dmg").path(percentEncoded: false)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Self.hdiutil(
            "create", "-quiet", "-size", "\(megabytes)m", "-fs", "APFS", "-volname",
            "JournalFull", image)
        device = try Self.disk(
            attachedBy: Self.hdiutil(
                "attach", "-plist", "-nobrowse", "-mountpoint",
                folder.path(percentEncoded: false), image))
    }

    /// Writes into a file until the disk refuses, in smaller and smaller
    /// pieces, so no room is left but `leavingMegabytes`; removing the
    /// file makes room again.
    func fill(leavingMegabytes: Int = 0) throws -> URL {
        let reserve = folder.appending(path: "Reserve")
        try Data(repeating: 0x5A, count: leavingMegabytes * 1_000_000).write(to: reserve)
        defer { Self.remove(reserve) }
        let filler = folder.appending(path: "Filler")
        FileManager.default.createFile(atPath: filler.path(percentEncoded: false), contents: nil)
        let handle = try FileHandle(forWritingTo: filler)
        defer { Self.close(handle) }
        for size in [65_536, 4_096, 512, 1] {
            let piece = Data(repeating: 0x5A, count: size)
            while Self.write(piece, to: handle) {}
        }
        return filler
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
    /// for a forced detach, as it has on CI. That detach unmounts the
    /// volume before it finds the disk busy, so where the volume was
    /// mounted names nothing to detach again (status 1); the disk does.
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

    /// hdiutil's status for a volume in use (`EBUSY`).
    private static let busy: Int32 = 16

    /// Whether `piece` fit on the disk.
    private static func write(_ piece: Data, to handle: FileHandle) -> Bool {
        do {
            try handle.write(contentsOf: piece)
            return true
        } catch {
            // The disk is full, which is what filling it is for.
            return false
        }
    }

    /// Removes `reserve`, the room a fill leaves.
    private static func remove(_ reserve: URL) {
        do {
            try FileManager.default.removeItem(at: reserve)
        } catch {
            Issue.record(error, "The room a fill leaves wasn't made")
        }
    }

    private static func close(_ handle: FileHandle) {
        do {
            try handle.close()
        } catch {
            Issue.record(error, "The filler wasn't closed")
        }
    }

    /// The image's own disk, of those an attach's `plist` names: the one
    /// its partition map is on.
    private static func disk(attachedBy plist: Data) throws -> String {
        let attached = try PropertyListDecoder().decode(Attached.self, from: plist)
        guard
            let disk = attached.entities.first(where: {
                $0.contentHint == "GUID_partition_scheme"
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
