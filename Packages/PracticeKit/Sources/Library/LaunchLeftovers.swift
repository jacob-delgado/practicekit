import Foundation

/// What earlier launches of the app left in a folder every launch writes
/// to, as each UI-test launch of PracticeKit writes its library, a model,
/// its imports and its reports to the temporary folder: the items whose
/// names start with one of ``prefixes``.
///
/// Two launches can run at once, as two runs of the UI tests did on
/// 2026-12-24, when each launch's sweep deleted the other's journal while
/// it was open. So a launch holds a lock in the first folder it makes
/// there (``hold(in:)``) for as long as it runs, and a sweep keeps that
/// folder and everything made since. A crash or Quit lets the lock go
/// with the process.
public struct LaunchLeftovers: Sendable {
    /// The folder the launches share.
    private let folder: URL
    /// How the names of what the launches write there start.
    private let prefixes: [String]

    /// What the launches writing items named with `prefixes` left in
    /// `folder`.
    public init(in folder: URL, prefixes: [String]) {
        self.folder = folder
        self.prefixes = prefixes
    }

    /// The name of the file in a launch's folder it holds a lock on while
    /// it runs (``hold(in:)``): hidden, as the folder may be a library.
    public static let lockFileName = ".launch.lock"

    /// A running launch's lock, held until it goes or the launch ends.
    public final class Hold: Sendable {
        private let descriptor: Int32

        fileprivate init(descriptor: Int32) {
            self.descriptor = descriptor
        }

        deinit { close(descriptor) }
    }

    /// Why a lock couldn't be held: its file couldn't be made, or the
    /// disk can't lock, by the system's error number.
    public struct Failure: Error, CustomStringConvertible {
        /// The lock's file.
        public let lock: String
        /// What the system said.
        public let errorNumber: Int32

        /// The lock and the system's reason, in a sentence.
        public var description: String {
            "The lock \(lock) couldn't be held: \(String(cString: strerror(errorNumber)))."
        }
    }

    /// Holds a lock in `item`, the first folder this launch made in the
    /// shared folder, or one it goes on with from the launch before. It's
    /// shared, so a relaunch holds it while the launch before still ends.
    /// A sweep looks at the lock by taking it alone for a moment
    /// (``sweep(launchedAt:)``), so the hold waits for the look to end,
    /// never going on without it; it throws only where the lock's file
    /// can't be made or the disk can't lock.
    public static func hold(in item: URL) throws -> Hold {
        let lock = item.appending(path: lockFileName).path(percentEncoded: false)
        let descriptor = open(lock, O_RDONLY | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o644)
        guard descriptor >= 0 else { throw Failure(lock: lock, errorNumber: errno) }
        var locked = flock(descriptor, LOCK_SH)
        // A signal can end the wait before the look does; wait again.
        while locked != 0, errno == EINTR { locked = flock(descriptor, LOCK_SH) }
        guard locked == 0 else {
            let failure = Failure(lock: lock, errorNumber: errno)
            close(descriptor)
            throw failure
        }
        return Hold(descriptor: descriptor)
    }

    /// Removes what launches that ended left: every item made before
    /// `launched`, when this launch began, and before every launch still
    /// running began, which holds the lock in its folder. A folder locked
    /// against changes is opened up first. An item that can't be read or
    /// removed stays, for a later launch's sweep.
    public func sweep(launchedAt launched: Date) {
        let items = items()
        var running: [URL: Date] = [:]
        for item in items { running[item] = Self.runningSince(item) }
        let keptSince = running.values.reduce(launched, min)
        for item in items where running[item] == nil {
            guard let modified = Self.modified(item), modified < keptSince else { continue }
            Self.remove(item)
        }
    }

    /// When the launch whose lock is in `item` began, if it still runs:
    /// as its lock was made. Everything it wrote came after.
    private static func runningSince(_ item: URL) -> Date? {
        let lock = item.appending(path: lockFileName)
        let descriptor = open(
            lock.path(percentEncoded: false), O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) != 0, errno == EWOULDBLOCK else { return nil }
        // Held, but undated: keep everything rather than guess.
        return modified(lock) ?? .distantPast
    }

    /// The items named with one of the prefixes; none where the folder
    /// can't be listed, so a later sweep tries again.
    private func items() -> [URL] {
        let all: [URL]
        do {
            all = try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
        } catch {
            return []
        }
        return all.filter { item in
            prefixes.contains { item.lastPathComponent.hasPrefix($0) }
        }
    }

    /// When `item` last changed; nil, and so kept, where it can't be read.
    private static func modified(_ item: URL) -> Date? {
        do {
            return try item.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
        } catch {
            return nil
        }
    }

    /// Removes `item`, a locked folder too. One that can't go stays.
    private static func remove(_ item: URL) {
        openUp(item)
        do {
            try FileManager.default.removeItem(at: item)
        } catch {
            // Left for a later launch's sweep, which tries it again.
        }
    }

    /// Opens up `folder` and every folder in it, as a locked one, a
    /// song's or the replies', can't be removed.
    private static func openUp(_ folder: URL) {
        let manager = FileManager.default
        let children: [URL]
        do {
            try manager.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: folder.path(percentEncoded: false))
            children = try manager.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.isDirectoryKey])
        } catch {
            // A file has nothing in it to open, and a folder that can't be
            // listed stays, as its removal fails.
            return
        }
        for child in children where isFolder(child) { openUp(child) }
    }

    private static func isFolder(_ item: URL) -> Bool {
        do {
            return try item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        } catch {
            return false
        }
    }
}
