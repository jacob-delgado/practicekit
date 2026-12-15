import Foundation
import Synchronization

/// Whether the library's drive answers, asked before saves that run on
/// the main actor are tried again as the app quits: a network volume gone
/// quiet hangs any read of it, and the app with it.
public enum LibraryDrive {
    /// Whether `folder`'s drive answers within `limit`: whether reading
    /// what the folder is comes back, saying it's there or that it isn't.
    public static func answers(at folder: URL, within limit: Duration = .seconds(5)) async -> Bool {
        let path = folder.path(percentEncoded: false)
        return await answers(within: limit) {
            // Only whether it comes back matters: a folder gone answers.
            _ = FileManager.default.fileExists(atPath: path)
        }
    }

    /// Whether `check` comes back within `limit`. It runs on a thread of
    /// its own, never awaited past the limit: a read of a drive that hangs
    /// can't be cancelled, so it is left to come back, or not, alone.
    public static func answers(
        within limit: Duration, _ check: @escaping @Sendable () -> Void
    ) async -> Bool {
        await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in
            let unanswered = Mutex<CheckedContinuation<Bool, Never>?>(answer)
            let reply = { @Sendable (answered: Bool) in
                let waiting = unanswered.withLock { waiting in
                    defer { waiting = nil }
                    return waiting
                }
                waiting?.resume(returning: answered)
            }
            // A thread of its own, not the cooperative pool's: a check
            // that hangs must not hold a thread Swift's tasks need.
            Thread.detachNewThread {
                check()
                reply(true)
            }
            Task {
                try? await Task.sleep(for: limit)
                reply(false)
            }
        }
    }
}
