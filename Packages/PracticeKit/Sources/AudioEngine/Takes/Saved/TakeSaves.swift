import Foundation
import os

/// Takes being converted and saved off the main actor. Quit waits for
/// them, so a take stopped just before Quit is kept, and asks about each
/// still being saved, known by its save's ID.
public enum TakeSaves {
    private static let pending = DispatchGroup()
    /// The saves under way, by ID. A save leaves it before `pending`, so
    /// once the group's notice comes, none is left.
    private static let underWay = OSAllocatedUnfairLock<Set<UUID>>(initialState: [])

    /// Waits until every take being saved is, `limit` at most: a drive
    /// that hangs mustn't hold Quit up for good. Returns the ones still
    /// being saved then, by their saves' IDs: none when they all were.
    /// Whichever comes first answers: the group's own notice, or the
    /// deadline, both GCD's, as the saves are counted in a group.
    public static func stillSaving(
        after limit: DispatchTimeInterval = .seconds(10)
    ) async -> Set<UUID> {
        let allSaved = await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in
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
        return allSaved ? [] : underWay.withLock { $0 }
    }

    /// Converts `recording` to the song's rate and saves it as the person
    /// `person`'s beside the song in `folder`, counted from now until it is
    /// written, as `id`. The task gives the name a damaged list of takes
    /// was set aside as, if one was.
    public static func save(
        _ recording: Recording, recordedBy person: UUID, in folder: URL, sampleRate: Double,
        as id: UUID = UUID()
    ) -> Task<String?, any Error> {
        save(as: id) {
            try TakeFiles.save(
                recording.take(), recordedBy: person, in: folder, sampleRate: sampleRate)
        }
    }

    /// Runs `work`, saving a take, off the main actor, counted from now
    /// until it ends, as `id`.
    public static func save<Saved: Sendable>(
        as id: UUID = UUID(), by work: @escaping @Sendable () throws -> Saved
    ) -> Task<Saved, any Error> {
        underWay.withLock { _ = $0.insert(id) }
        pending.enter()
        // Detached: converting and writing a long take is file work that
        // mustn't run on the caller's actor, the main one.
        return Task.detached(priority: .userInitiated) {
            defer {
                underWay.withLock { _ = $0.remove(id) }
                pending.leave()
            }
            return try work()
        }
    }
}
