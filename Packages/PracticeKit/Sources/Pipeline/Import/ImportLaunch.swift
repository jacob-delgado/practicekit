import Foundation
import Synchronization

/// One run of the app, on one Mac. Each import assembles its song in a
/// working folder of its run's, under the library's hidden `.importing/`,
/// so a later run can tell what an earlier one left from an import still
/// going, and leave alone what another Mac's runs left: a library synced
/// or shared may be open on two Macs at once.
///
/// A run holds a lock on a file in its folder in each library it imports
/// into, from its first import there until it ends (``lockFileName``):
/// another copy of PracticeKit on the same Mac, such as a build beside
/// the installed app, then sweeps none of its imports while it runs. A
/// crash or Quit lets the lock go with the process.
public final class ImportLaunch: Sendable {
    /// The Mac it runs on, or rather the person's account on it.
    public let mac: String
    let id: UUID
    /// The descriptors of the lock files it holds, by its folder's path.
    private let held = Mutex<[String: Int32]>([:])

    /// A run of its own on `mac`: a test's earlier launch, or another
    /// Mac's. It ends, letting its locks go, as nothing holds it.
    public init(on mac: String) {
        self.mac = mac
        id = UUID()
    }

    deinit {
        held.withLock { held in
            for descriptor in held.values { close(descriptor) }
        }
    }

    /// This run of the app.
    public static let current = ImportLaunch(on: thisMac())

    /// The name of the file in a run's folder that it holds a lock on
    /// while it runs.
    public static let lockFileName = "launch.lock"

    /// Holds this run's lock in `folder`, its folder in a library, made if
    /// need be, until it ends. Where it can't, as on a disk that can't
    /// lock, a sweep leaves the run's imports a week instead.
    func holdLock(in folder: URL) {
        let path = folder.path(percentEncoded: false)
        held.withLock { held in
            for (folder, descriptor) in held where !Self.isLinked(descriptor) {
                close(descriptor)
                held[folder] = nil
            }
            guard held[path] == nil else { return }
            do {
                try FileManager.default.createDirectory(
                    at: folder, withIntermediateDirectories: true)
            } catch {
                // No lock: the import that follows says why it can't save.
                return
            }
            let lock = folder.appending(path: Self.lockFileName).path(percentEncoded: false)
            let descriptor = open(lock, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o644)
            guard descriptor >= 0 else { return }
            guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
                close(descriptor)
                return
            }
            held[path] = descriptor
        }
    }

    /// Whether the lock file `descriptor` opened is still in its folder:
    /// one deleted with its library, or its folder, protects nothing, so
    /// it is let go.
    private static func isLinked(_ descriptor: Int32) -> Bool {
        var status = stat()
        return fstat(descriptor, &status) == 0 && status.st_nlink > 0
    }

    /// Who this Mac and account are to a library's working folders: the
    /// Mac's hardware UUID and the account's user ID. Where the Mac won't
    /// say, a name of this launch's own, which sweeps nothing an earlier
    /// launch left rather than risk another Mac's.
    private static func thisMac() -> String {
        var host = [UInt8](repeating: 0, count: 16)
        var wait = timespec(tv_sec: 1, tv_nsec: 0)
        guard gethostuuid(&host, &wait) == 0 else { return UUID().uuidString }
        return host.map { String(format: "%02X", $0) }.joined() + "-\(getuid())"
    }
}

/// A run's lock, as a sweep finds it in the run's folder.
enum LaunchLock {
    /// No run holds it: the sweep holds it now, until it lets it go.
    case taken(Int32)
    /// A run still holds it: its imports may be going.
    case held
    /// None there, or the disk can't lock: only time tells.
    case unavailable

    /// Takes the lock of the run whose folder is `folder`, if it can.
    static func take(in folder: URL) -> LaunchLock {
        let lock = folder.appending(path: ImportLaunch.lockFileName).path(percentEncoded: false)
        let descriptor = open(lock, O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else { return .unavailable }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let reason = errno
            close(descriptor)
            return reason == EWOULDBLOCK ? .held : .unavailable
        }
        return .taken(descriptor)
    }

    /// Whether the sweep holds it.
    var isTaken: Bool {
        if case .taken = self { true } else { false }
    }

    /// Lets it go, if the sweep holds it.
    func release() {
        if case .taken(let descriptor) = self { close(descriptor) }
    }
}
