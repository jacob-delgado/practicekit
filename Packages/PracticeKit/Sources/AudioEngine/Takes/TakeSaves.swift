import Foundation
import os

/// Takes being converted and saved off the main actor. Quit waits for
/// them, so a take stopped just before Quit is kept.
public enum TakeSaves {
    private static let pending = DispatchGroup()

    /// Waits until every take being saved is, `limit` at most: a drive
    /// that hangs mustn't hold Quit up for good. Returns whether they all
    /// were. Whichever comes first answers: the group's own notice, or
    /// the deadline, both GCD's, as the saves are counted in a group.
    public static func allSaved(within limit: DispatchTimeInterval = .seconds(10)) async -> Bool {
        await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in
            let unanswered = OSAllocatedUnfairLock<CheckedContinuation<Bool, Never>?>(
                initialState: answer)
            let reply = { @Sendable (saved: Bool) in
                let waiting = unanswered.withLock { waiting in
                    defer { waiting = nil }
                    return waiting
                }
                waiting?.resume(returning: saved)
            }
            pending.notify(queue: .global()) { reply(true) }
            DispatchQueue.global().asyncAfter(deadline: .now() + limit) { reply(false) }
        }
    }

    /// Converts `recording` to the song's rate and saves it beside the song
    /// in `folder`, counted from now until it is written. The task gives
    /// the name a damaged list of takes was set aside as, if one was.
    public static func save(
        _ recording: Recording, in folder: URL, sampleRate: Double
    ) -> Task<String?, any Error> {
        save { try TakeFiles.save(recording.take(), in: folder, sampleRate: sampleRate) }
    }

    /// Runs `work`, saving a take, off the main actor, counted from now
    /// until it ends.
    public static func save<Saved: Sendable>(
        by work: @escaping @Sendable () throws -> Saved
    ) -> Task<Saved, any Error> {
        pending.enter()
        // Detached: converting and writing a long take is file work that
        // mustn't run on the caller's actor, the main one.
        return Task.detached(priority: .userInitiated) {
            defer { pending.leave() }
            return try work()
        }
    }
}
