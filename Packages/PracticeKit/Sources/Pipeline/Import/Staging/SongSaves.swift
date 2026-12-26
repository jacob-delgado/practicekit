import Foundation
import Library
import PracticeVocabulary

/// The songs an import is saving now, for the whole app, and the imports
/// waiting their turn to save them, first come, first served: each
/// window imports apart, so two can save one song at once.
///
/// - A song's tracks are replaced in its turn (``Turn/tracks(of:)``). A
///   replacement deletes, as the song's old tracks, every folder of
///   tracks the song held as its new ones moved in, so one running beside
///   another would delete the tracks the other moved in, the journal
///   naming them. One at a time, each replacement's old tracks are the
///   ones the journal names, and the song keeps its old tracks or its
///   new, never neither.
/// - A new song is placed and saved in its file's title's turn in its
///   library (``Turn/newSong(titled:in:)``): two windows importing one
///   file would each find no song of it and make two; one at a time, the
///   second finds the first's. The title is the file's own, never as
///   numbered beside another song ("Name 2"), which the library's songs
///   decide as each import begins and may change between the two.
///
/// Apart from the separation's line, which is held only while a song
/// separates: saves wait here once it has passed on.
actor SongSaves {
    /// The app's one, which every window's imports share.
    static let shared = SongSaves()

    /// What an import waits its turn for.
    enum Turn: Hashable, Sendable {
        /// Replacing the tracks of the song `id`.
        case tracks(of: SongID)
        /// Placing and saving a new song from a file titled `title`, in
        /// the library whose folder is at `path`.
        case newSong(titled: String, atPath: String)

        /// Placing and saving a new song from a file titled `title`, in
        /// `library`: its folder known by its path, standardized as a folder's, so one
        /// folder is one turn however its URL was made, with a slash at
        /// its end or without.
        static func newSong(titled title: String, in library: LibraryLocation) -> Turn {
            let folder = URL(
                filePath: library.folder.path(percentEncoded: false), directoryHint: .isDirectory)
            return .newSong(
                titled: title, atPath: folder.standardizedFileURL.path(percentEncoded: false))
        }
    }

    /// The imports waiting for each turn, in order: a turn listed is
    /// taken now.
    private var waiting: [Turn: [Waiter]] = [:]

    /// An import waiting its turn.
    private struct Waiter {
        /// Which, to take it out of the line when it is stopped.
        let id: UUID
        /// Resumed as its turn comes, or thrown at as it is stopped.
        let turnCame: CheckedContinuation<Void, any Error>
    }

    /// What `save` returns, run in `turn`, once no other import has it.
    /// Stopped while it waits, it leaves the line at once and throws
    /// `CancellationError`, as nothing of the song has changed yet, and
    /// another's save may be long on a slow disk.
    nonisolated func oneAtATime<Result>(
        _ turn: Turn, _ save: () async throws -> Result
    ) async throws -> Result {
        try await take(turn)
        do {
            let result = try await save()
            await pass(turn)
            return result
        } catch {
            await pass(turn)
            throw error
        }
    }

    /// Returns once `turn` is this import's: at once when no other import
    /// has it, else once those before it have.
    private func take(_ turn: Turn) async throws {
        guard waiting[turn] != nil else {
            waiting[turn] = []
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { turnCame in
                joinLine(Waiter(id: id, turnCame: turnCame), for: turn)
            }
        } onCancel: {
            // Called where the import was stopped; the line is the actor's.
            Task { await self.leaveLine(id, for: turn) }
        }
    }

    /// Puts `waiter` in `turn`'s line, unless its import was stopped
    /// already.
    private func joinLine(_ waiter: Waiter, for turn: Turn) {
        guard !Task.isCancelled else {
            waiter.turnCame.resume(throwing: CancellationError())
            return
        }
        waiting[turn, default: []].append(waiter)
    }

    /// Takes the import waiting as `id`, stopped, out of `turn`'s line;
    /// one given the turn already has left it.
    private func leaveLine(_ id: UUID, for turn: Turn) {
        guard let place = waiting[turn]?.firstIndex(where: { $0.id == id }) else { return }
        let leaving = waiting[turn]?.remove(at: place)
        leaving?.turnCame.resume(throwing: CancellationError())
    }

    /// The import with `turn` is done: the first waiting has it next, or
    /// none does.
    private func pass(_ turn: Turn) {
        guard var line = waiting[turn], !line.isEmpty else {
            waiting[turn] = nil
            return
        }
        let next = line.removeFirst()
        waiting[turn] = line
        next.turnCame.resume()
    }
}
