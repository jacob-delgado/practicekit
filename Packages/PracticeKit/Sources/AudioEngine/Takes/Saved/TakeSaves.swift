import Foundation
import PracticeVocabulary
import os

/// Takes being converted and saved off the main actor, each counted until
/// it is written. Quit waits for them all, so a take stopped just before
/// Quit is kept, and asks about each still being saved, known by its
/// save's ID; a person's removal waits for theirs before deleting their
/// takes, so one being saved as they go isn't written after.
public enum TakeSaves {
    private static let pending = DispatchGroup()
    /// Each person's saves under way, counted apart, by their ID: waiting
    /// for one person's never waits on anyone else's. Made as a person
    /// first saves, and kept, as people are few.
    private static let pendingOfPerson = OSAllocatedUnfairLock<[UUID: DispatchGroup]>(
        initialState: [:])
    /// The saves under way, by ID, each with the person whose take it
    /// is. A save leaves it before the groups, so once a group's notice
    /// comes, none of its saves is left.
    private static let underWay = OSAllocatedUnfairLock<[UUID: UUID]>(initialState: [:])

    /// Waits until every take being saved is, `limit` at most: a drive
    /// that hangs mustn't hold Quit up for good. Returns the ones still
    /// being saved then, by their saves' IDs: none when they all were.
    public static func stillSaving(
        after limit: DispatchTimeInterval = .seconds(10)
    ) async -> Set<UUID> {
        await isDone(pending, within: limit) ? [] : Set(underWay.withLock { $0.keys })
    }

    /// Waits until every take of the person `person`'s being saved is,
    /// `limit` at most, as ``stillSaving(after:)`` waits for everyone's,
    /// and returns theirs still being saved then: none when they all were.
    public static func stillSaving(
        recordedBy person: UUID, after limit: DispatchTimeInterval = .seconds(10)
    ) async -> Set<UUID> {
        guard await !isDone(pending(of: person), within: limit) else { return [] }
        return Set(underWay.withLock { $0.filter { $0.value == person }.keys })
    }

    /// Whether every save `group` counts ended within `limit`. Whichever
    /// comes first answers: the group's own notice, or the deadline, both
    /// GCD's, as the saves are counted in a group.
    private static func isDone(
        _ group: DispatchGroup, within limit: DispatchTimeInterval
    ) async
        -> Bool
    {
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
            group.notify(queue: .global()) { reply(true) }
            DispatchQueue.global().asyncAfter(deadline: .now() + limit) { reply(false) }
        }
    }

    /// The count of the person `person`'s saves under way.
    private static func pending(of person: UUID) -> DispatchGroup {
        pendingOfPerson.withLock { groups in
            if let group = groups[person] { return group }
            let group = DispatchGroup()
            groups[person] = group
            return group
        }
    }

    /// Converts `recording` to the song's rate and saves its sound as the
    /// person `person`'s take `id`, recorded at `recordedAt` (as it
    /// stopped, not as it is written), beside the song in `folder`, counted
    /// from now until it is written, as `id`. The task gives the take's
    /// row, for the journal to keep.
    public static func save(
        _ recording: Recording, as id: UUID = UUID(), recordedBy person: UUID,
        at recordedAt: Date = .now, in folder: URL, sampleRate: Double
    ) -> Task<TakeFacts, any Error> {
        save(as: id, recordedBy: person) {
            try TakeFiles.save(
                recording.take(id: id), recordedBy: person, at: recordedAt, in: folder,
                sampleRate: sampleRate)
        }
    }

    /// Runs `work`, saving a take the person `person` recorded, off the
    /// main actor, counted from now until it ends, as `id`. `work` is
    /// async, so a test holds a save at an `await`, never blocking a
    /// thread of Swift's pool.
    public static func save<Saved: Sendable>(
        as id: UUID = UUID(), recordedBy person: UUID,
        by work: @escaping @Sendable () async throws -> Saved
    ) -> Task<Saved, any Error> {
        let theirs = pending(of: person)
        underWay.withLock { $0[id] = person }
        pending.enter()
        theirs.enter()
        // Detached: converting and writing a long take is file work that
        // mustn't run on the caller's actor, the main one.
        return Task.detached(priority: .userInitiated) {
            defer {
                underWay.withLock { $0[id] = nil }
                theirs.leave()
                pending.leave()
            }
            return try await work()
        }
    }
}
