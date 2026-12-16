import Foundation
import Journal
import Testing

/// A journal on a disk that fills up: a save fails, the journal closes and
/// refuses every write, and once there is room a journal opened afresh
/// holds what was saved and nothing of the write that failed; a full disk
/// refuses to open one. On a real disk image made and filled here, so it
/// runs only when `JOURNAL_DISK_IMAGE_TESTS` is 1, as `just
/// test-journal-disk` sets it. The image is larger than the room an open
/// asks for (100 MB), so the journal opens before it fills.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["JOURNAL_DISK_IMAGE_TESTS"] == "1"))
struct FullDiskTests {
    @Test func aJournalOnAFullDiskClosesAndOpensAfreshWithoutWhatFailed() throws {
        // Arrange: Ana saved on a small disk, then the disk filled up
        let disk = try DiskImage(megabytes: Self.megabytes)
        defer { disk.detach() }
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

    @Test func aFullDiskRefusesToOpenAJournal() throws {
        // Arrange: Ana's journal, on a disk that filled up since
        let disk = try DiskImage(megabytes: Self.megabytes)
        defer { disk.detach() }
        let folder = disk.folder.appending(path: "Journal", directoryHint: .isDirectory)
        try Journal(storage: .folder(folder)).addPerson(named: "Ana", role: .student)
        _ = try disk.fill()

        // Act & Assert
        #expect(throws: Journal.OpenFailure.unavailable(.full)) {
            try Journal(storage: .folder(folder))
        }
        #expect(Journal.whyUnavailable(in: folder) == .full)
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
        try Self.hdiutil(
            "attach", "-quiet", "-nobrowse", "-mountpoint", folder.path(percentEncoded: false),
            image)
    }

    /// Writes into a file until the disk refuses, in smaller and smaller
    /// pieces, so no room is left; removing the file makes room again.
    func fill() throws -> URL {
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
    func detach() {
        do {
            try Self.hdiutil("detach", "-quiet", "-force", folder.path(percentEncoded: false))
            try FileManager.default.removeItem(at: work)
        } catch {
            Issue.record(error, "The disk image stayed at \(work.path(percentEncoded: false))")
        }
    }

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

    private static func close(_ handle: FileHandle) {
        do {
            try handle.close()
        } catch {
            Issue.record(error, "The filler wasn't closed")
        }
    }

    private static func hdiutil(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure(arguments: arguments, status: process.terminationStatus)
        }
    }
}
