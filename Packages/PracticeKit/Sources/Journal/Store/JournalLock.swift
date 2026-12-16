import Foundation

/// The lock one run of the app holds on `journal.lock` in its journal's
/// folder, for as long as it runs, so a second copy of PracticeKit (a
/// build beside the installed app) never opens the same journal: two
/// copies saving to one store don't fail, but each shows history the
/// other changed. A crash or Quit lets it go with the process.
public final class JournalLock: Sendable {
    /// Why the lock couldn't be taken.
    public enum Failure: Error, Equatable {
        /// Another run holds it.
        case heldElsewhere
        /// Its folder or file couldn't be made, or the disk can't lock.
        case couldNotMake
    }

    /// The lock's file.
    public let file: URL
    private let descriptor: Int32

    private init(file: URL, descriptor: Int32) {
        self.file = file
        self.descriptor = descriptor
    }

    deinit { close(descriptor) }

    /// The lock in `folder`, made if need be, held until it goes.
    public static func take(in folder: URL) throws(Failure) -> JournalLock {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw .couldNotMake
        }
        let file = folder.appending(path: "journal.lock")
        let descriptor = open(
            file.path(percentEncoded: false), O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o644)
        guard descriptor >= 0 else { throw .couldNotMake }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            let reason = errno
            close(descriptor)
            throw reason == EWOULDBLOCK ? .heldElsewhere : .couldNotMake
        }
        return JournalLock(file: file, descriptor: descriptor)
    }
}
