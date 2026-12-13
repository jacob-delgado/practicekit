import Foundation
import os

/// A mistake in the app, never the person's: what the code rules out
/// happened, as a refusal its caller made sure couldn't come. A debug
/// build stops where it happened; a release build logs it, and carries on
/// as the refusal left things.
enum Mistake {
    private static let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "PracticeKit", category: "Mistake")

    /// Says that `what` happened, at `file` and `line`: logged in public,
    /// so `what` names no person and nothing of theirs.
    static func report(_ what: String, file: StaticString = #fileID, line: UInt = #line) {
        log.fault(
            "\(what, privacy: .public) (\(String(describing: file), privacy: .public):\(line))")
        assertionFailure(what, file: file, line: line)
    }
}
