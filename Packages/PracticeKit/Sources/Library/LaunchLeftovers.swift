import Foundation

/// What earlier launches of the app left in a folder every launch writes
/// to, as each UI-test launch of PracticeKit writes its library, a model,
/// its imports and its reports to the temporary folder: the items whose
/// names start with one of ``prefixes``.
///
/// Two launches can run at once, as two runs of the UI tests did on
/// 2026-12-24, when each launch's sweep deleted the other's journal while
/// it was open. So a launch holds a lock in the first folder it makes
/// there (``hold(in:for:)``) for as long as it runs, and a sweep keeps
/// that folder and everything made since. A crash or Quit lets the lock
/// go with the process.
///
/// A test's relaunch goes on with the folder the launch before it made,
/// but the test ends that launch before opening the app again, so for the
/// seconds the relaunch takes to start nothing holds the lock. So a hold
/// touches its lock as it is held and every few seconds after, and a lock
/// another run's launch touched within the last twenty seconds counts as
/// a running launch's: the folder is kept between a launch and its
/// relaunch, and an ended launch's is swept twenty seconds after it ended.
/// A run's own launches go one at a time (``Run``), so as one sweeps, none
/// of the others is between its quit and its relaunch: each lock says
/// whose run it is, and one of the sweeping launch's own run, let go, is
/// swept at once. So a run ends with its last launch's items alone, not
/// those of every launch in its last twenty seconds.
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
    /// it runs (``hold(in:for:)``): hidden, as the folder may be a library.
    public static let lockFileName = ".launch.lock"

    /// A run of launches, one after another and never two at once, as a
    /// run of the UI tests launches the app for one test at a time, and
    /// again within a test for its relaunch. As one of its launches
    /// sweeps, the run's others have ended, each relaunch come and gone.
    public struct Run: Sendable, Equatable {
        /// The token every launch of the run is given.
        public let token: String

        /// The run whose launches are given `token`.
        public init(token: String) {
            self.token = token
        }
    }

    /// How long after it was last touched a lock another run's launch let
    /// go counts as a running launch's: a launch between its quit and its
    /// relaunch. It covers a touch's interval and a loaded runner's
    /// relaunch, which holds the lock seconds after it is opened.
    private static let freshFor: TimeInterval = 20

    /// How often a hold touches its lock while held.
    private static let touchEvery = Duration.seconds(5)

    /// A running launch's lock, held until it goes or the launch ends, and
    /// touched meanwhile.
    public final class Hold: Sendable {
        private let descriptor: Int32
        /// Touches the lock every interval until the hold goes.
        private let keepingFresh: Task<Void, Never>

        fileprivate init(descriptor: Int32, lock: String, touchingEvery interval: Duration) {
            self.descriptor = descriptor
            touch(lock)
            // A task of the hold's own: the hold lasts the whole launch,
            // with no caller to await the touches, and it ends them as it
            // goes.
            keepingFresh = Task {
                while true {
                    do {
                        try await Task.sleep(for: interval)
                    } catch {
                        return  // Cancelled: the hold went.
                    }
                    touch(lock)
                }
            }
        }

        deinit {
            keepingFresh.cancel()
            close(descriptor)
        }
    }

    /// Marks `lock` touched now. One that fails leaves only the gap
    /// before a relaunch unguarded: the lock holds while the launch runs.
    private static func touch(_ lock: String) {
        _ = utimes(lock, nil)
    }

    /// Why a lock couldn't be held: its file couldn't be made or written,
    /// or the disk can't lock, by the system's error number.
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

    /// Holds a lock in `item`, the first folder this launch of `run` made
    /// in the shared folder, or one it goes on with from the launch
    /// before, writes `run` in it, and keeps it touched while held. A
    /// sweep looks at the lock by taking it alone for a moment
    /// (``sweep(launchedAt:in:)``), so the hold, which shares it, waits
    /// for the look to end, never going on without it; it throws only
    /// where the lock's file can't be made or written, or the disk can't
    /// lock.
    public static func hold(in item: URL, for run: Run) throws -> Hold {
        try hold(in: item, for: run, touchingEvery: touchEvery)
    }

    /// Holds a lock in `item` as ``hold(in:for:)`` does, touching it every
    /// `interval`: a test's seam, to see the touches in a moment.
    package static func hold(
        in item: URL, for run: Run, touchingEvery interval: Duration
    ) throws -> Hold {
        let lock = item.appending(path: lockFileName).path(percentEncoded: false)
        let descriptor = open(lock, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o644)
        guard descriptor >= 0 else { throw Failure(lock: lock, errorNumber: errno) }
        var locked = flock(descriptor, LOCK_SH)
        // A signal can end the wait before the look does; wait again.
        while locked != 0, errno == EINTR { locked = flock(descriptor, LOCK_SH) }
        guard locked == 0, record(run, in: descriptor) else {
            let failure = Failure(lock: lock, errorNumber: errno)
            close(descriptor)
            throw failure
        }
        return Hold(descriptor: descriptor, lock: lock, touchingEvery: interval)
    }

    /// Writes `run` in the lock open on `descriptor`, in place of what was
    /// there, for a sweep that finds the lock let go (``run(of:)``);
    /// whether it was written whole.
    private static func record(_ run: Run, in descriptor: Int32) -> Bool {
        let token = Array(run.token.utf8)
        guard ftruncate(descriptor, 0) == 0 else { return false }
        let written = token.withUnsafeBytes { bytes in
            pwrite(descriptor, bytes.baseAddress, bytes.count, 0)
        }
        return written == token.count
    }

    /// Removes what launches that ended left: every item made before
    /// `launched`, when this launch of `run` began, and before every
    /// launch still running began: one that holds the lock in its folder,
    /// or another run's that touched it within the last twenty seconds,
    /// between its quit and its relaunch. A folder locked against changes
    /// is opened up first. An item that can't be read or removed stays,
    /// for a later launch's sweep.
    public func sweep(launchedAt launched: Date, in run: Run) {
        let items = items()
        var running: [URL: Date] = [:]
        for item in items { running[item] = Self.runningSince(item, sweptIn: run) }
        let keptSince = running.values.reduce(launched, min)
        for item in items where running[item] == nil {
            guard let modified = Self.modified(item), modified < keptSince else { continue }
            Self.remove(item)
        }
    }

    /// When the launch whose lock is in `item` began, if it still runs,
    /// holding its lock or between its quit and its relaunch, as a sweep
    /// by a launch of `run` sees it: as its lock was made. Everything it
    /// wrote came after.
    private static func runningSince(_ item: URL, sweptIn run: Run) -> Date? {
        let lock = item.appending(path: lockFileName)
        let descriptor = open(
            lock.path(percentEncoded: false), O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        let isHeld = flock(descriptor, LOCK_EX | LOCK_NB) != 0 && errno == EWOULDBLOCK
        guard isHeld || mayBeRelaunched(lock, sweptIn: run) else { return nil }
        // Running, but undated: keep everything rather than guess.
        return made(lock) ?? .distantPast
    }

    /// Whether the launch whose lock, let go, is `lock` may be between its
    /// quit and its relaunch: another run's, touched within the last
    /// ``freshFor``. One of `run`'s own has ended, as `run`'s launches go
    /// one at a time: its relaunch, if it had one, came before the launch
    /// that sweeps. A lock that names no run, as one just made names none
    /// until its hold writes it, counts as another run's.
    private static func mayBeRelaunched(_ lock: URL, sweptIn run: Run) -> Bool {
        isFresh(lock) && Self.run(of: lock) != run
    }

    /// The run whose launch holds or held `lock`, as the hold wrote it;
    /// nil where it can't be read.
    private static func run(of lock: URL) -> Run? {
        do {
            return Run(token: try String(contentsOf: lock, encoding: .utf8))
        } catch {
            return nil
        }
    }

    /// Whether `lock` was touched within the last ``freshFor``.
    private static func isFresh(_ lock: URL) -> Bool {
        guard let touched = modified(lock) else { return false }
        return Date.now.timeIntervalSince(touched) < freshFor
    }

    /// When `item` was made; nil where it can't be read.
    private static func made(_ item: URL) -> Date? {
        do {
            return try item.resourceValues(forKeys: [.creationDateKey]).creationDate
        } catch {
            return nil
        }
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
