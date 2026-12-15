import Foundation
import Library
import Pipeline
import Testing

/// Another run of PracticeKit still going on this Mac, as a build beside
/// the installed app, keeps its imports from a sweep by the lock it holds
/// in its folder, until it ends; a run that can't be locked is left a
/// week, as another Mac's is.
struct ImportSweepRunTests {
    @Test func anotherRunStillGoingKeepsItsImportsUntilItEnds() async throws {
        // Arrange: tracks aside in a run of PracticeKit that another copy
        // of it, still running on this Mac, holds
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let (_, mark) = try await ImportSweepTests.tracksCaughtAside(in: workspace, on: mac)
        let running = try #require(Self.LockHeld(launchOf: mac, in: workspace))

        // Act: this run opens the library
        let whileRunning = ImportSweepTests.sweep(workspace, on: mac)

        // Assert: left to it, whole
        #expect(whileRunning == SweptTracks())
        #expect(!FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))

        // Act: the other copy quits, and a window opens again
        running.release()
        let once = ImportSweepTests.sweep(workspace, on: mac)

        // Assert: put back, and nothing left of the other copy's run
        #expect(once.putBack == ["Song"])
        #expect(workspace.leftovers.isEmpty)
        #expect(Self.lockFile(ofLaunchOf: mac, in: workspace) == nil)
    }

    @Test func aRunThatCantBeLockedIsLeftAWeek() async throws {
        // Arrange: tracks aside in a run with no lock, as on a disk that
        // can't lock, or in a build from before locks
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let (_, mark) = try await ImportSweepTests.tracksCaughtAside(in: workspace, on: mac)
        let lock = try #require(Self.lockFile(ofLaunchOf: mac, in: workspace))
        try FileManager.default.removeItem(at: lock)

        // Act: a window opens the library now
        let now = ImportSweepTests.sweep(workspace, on: mac)

        // Assert: left, as an import may still be going
        #expect(now == SweptTracks())

        // Act: a window opens it once no import could be going
        let later = ImportSweepTests.sweep(workspace, on: mac, at: ImportSweepTests.pastAnyImport)

        // Assert
        #expect(later.putBack == ["Song"])
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
    }

    @Test func anotherMacsRunStillGoingIsLeftWhole() throws {
        // Arrange: a week-old import of a run another Mac still holds
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let launch = ".importing/\(mac)/\(UUID())"
        try ImportSweepTests.leave("drums.flac", at: "\(launch)/\(UUID())/stems", in: workspace)
        try ImportSweepTests.leave(ImportLaunch.lockFileName, at: launch, in: workspace)
        let running = try #require(Self.LockHeld(launchOf: mac, in: workspace))
        defer { running.release() }
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = ImportSweepTests.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: ImportSweepTests.pastAnyImport)

        // Assert
        #expect(swept == SweptTracks())
        #expect(trash.names.isEmpty)
        #expect(workspace.leftovers.count == 1)
    }
}

/// The runs' locks, as the tests find and hold them.
extension ImportSweepRunTests {
    /// The lock file of the one run of `mac` whose imports are in
    /// `workspace`'s library; nil when there is none.
    private static func lockFile(ofLaunchOf mac: String, in workspace: Workspace) -> URL? {
        let launches = workspace.library.folder.appending(path: ".importing/\(mac)")
        let found: [URL]
        do {
            found = try FileManager.default.contentsOfDirectory(
                at: launches, includingPropertiesForKeys: nil)
        } catch {
            // No run of it imported here.
            return nil
        }
        let lock = found.first?.appending(path: ImportLaunch.lockFileName)
        guard found.count == 1, let lock,
            FileManager.default.fileExists(atPath: lock.path(percentEncoded: false))
        else { return nil }
        return lock
    }

    /// The lock of the one run of `mac` in `workspace`'s library, held as
    /// another copy of PracticeKit holds it while it runs: through a file
    /// descriptor of its own, which a lock taken in this process meets as
    /// it would another's.
    private final class LockHeld {
        private let descriptor: Int32

        init?(launchOf mac: String, in workspace: Workspace) {
            guard let file = ImportSweepRunTests.lockFile(ofLaunchOf: mac, in: workspace) else {
                return nil
            }
            let descriptor = open(file.path(percentEncoded: false), O_RDONLY | O_CLOEXEC)
            guard descriptor >= 0 else { return nil }
            guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
                close(descriptor)
                return nil
            }
            self.descriptor = descriptor
        }

        /// Lets the lock go, as the other copy does as it quits.
        func release() {
            close(descriptor)
        }
    }
}
