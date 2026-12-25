import Foundation
import PracticeVocabulary

/// The songs whose tracks an import is replacing now, for the whole app,
/// and the imports waiting their turn to replace them, first come, first
/// served. Each window imports apart, so two can separate one song again
/// at once; a replacement deletes, as the song's old tracks, every folder
/// of tracks the song held as its new ones moved in, so one running
/// beside another would delete the tracks the other moved in, the
/// journal naming them. One at a time, each replacement's old tracks are
/// the ones the journal names, and the song keeps its old tracks or its
/// new, never neither.
actor SongReplacements {
    /// The app's one, which every window's imports share.
    static let shared = SongReplacements()

    /// The imports waiting to replace each song's tracks, in order, by
    /// song: a song listed has its tracks being replaced now.
    private var waiting: [SongID: [Waiter]] = [:]

    /// An import waiting its turn to replace a song's tracks.
    private struct Waiter {
        /// Which, to take it out of the line when it is stopped.
        let id: UUID
        /// Resumed as its turn comes, or thrown at as it is stopped.
        let turnCame: CheckedContinuation<Void, any Error>
    }

    /// What `replace` returns, run once no other import is replacing
    /// `song`'s tracks. Stopped while it waits, it leaves the line at once
    /// and throws `CancellationError`, as nothing of the song has changed
    /// yet, and another's replacement may be long on a slow disk.
    nonisolated func oneAtATime<Result>(
        replacing song: SongID, _ replace: () async throws -> Result
    ) async throws -> Result {
        try await take(song)
        do {
            let result = try await replace()
            await pass(song)
            return result
        } catch {
            await pass(song)
            throw error
        }
    }

    /// Returns once `song`'s tracks are this import's to replace: at once
    /// when no other import replaces them, else once those before it have.
    private func take(_ song: SongID) async throws {
        guard waiting[song] != nil else {
            waiting[song] = []
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { turnCame in
                joinLine(Waiter(id: id, turnCame: turnCame), for: song)
            }
        } onCancel: {
            // Called where the import was stopped; the line is the actor's.
            Task { await self.leaveLine(id, for: song) }
        }
    }

    /// Puts `waiter` in `song`'s line, unless its import was stopped
    /// already.
    private func joinLine(_ waiter: Waiter, for song: SongID) {
        guard !Task.isCancelled else {
            waiter.turnCame.resume(throwing: CancellationError())
            return
        }
        waiting[song, default: []].append(waiter)
    }

    /// Takes the import waiting as `id`, stopped, out of `song`'s line;
    /// one given the turn already has left it.
    private func leaveLine(_ id: UUID, for song: SongID) {
        guard let place = waiting[song]?.firstIndex(where: { $0.id == id }) else { return }
        let leaving = waiting[song]?.remove(at: place)
        leaving?.turnCame.resume(throwing: CancellationError())
    }

    /// The import replacing `song`'s tracks is done: the first waiting
    /// replaces them next, or none does.
    private func pass(_ song: SongID) {
        guard var line = waiting[song], !line.isEmpty else {
            waiting[song] = nil
            return
        }
        let next = line.removeFirst()
        waiting[song] = line
        next.turnCame.resume()
    }
}
