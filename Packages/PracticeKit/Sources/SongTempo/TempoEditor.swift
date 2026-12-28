import Foundation
import Library
import PracticeVocabulary

/// A player's changes to its song's tempo: each worked out from the song's
/// files as saved, saved with the corrector, shown, and offered to Edit ›
/// Undo, which steps back through them one at a time, and Redo, forward
/// again, until the player closes (``close()``). What can't be saved is
/// said through `problems`, to try again; trying a failed save again
/// saves the change worked out the first time, even once the player is
/// gone, and offers no Undo then.
@MainActor
public final class TempoEditor {
    /// What saves the changes, shared by every window.
    public let corrector: TempoCorrector
    private let problems: LibraryProblems
    /// Plays the song with the tempo saved: only the tempo, as the song
    /// an undo hands back was taken as the change was made.
    private let show: @MainActor (SongTempo) -> Void
    /// The corrections published by the changes, undos and redos made
    /// here, so Undo and Redo here end only when the song changes
    /// elsewhere.
    private var made: Set<UUID> = []
    /// Edit › Undo and Redo of the changes made here, on the undo manager
    /// of the window the player shows in.
    private let offers = UndoOffers()

    /// What Edit › Undo and Redo name a change to the song's tempo.
    public static let undoName = "Change Song Tempo"

    /// Changes tempos with `corrector`, saying what fails through
    /// `problems`, and plays each song with its tempo as saved by `show`.
    public init(
        corrector: TempoCorrector, problems: LibraryProblems,
        show: @escaping @MainActor (SongTempo) -> Void
    ) {
        self.corrector = corrector
        self.problems = problems
        self.show = show
    }

    /// Changes `song`'s tempo by `correction`, or confirms it as found
    /// when nil, for `undoManager`, the player's window's, to put back.
    public func change(
        _ correction: TempoCorrection?, of song: Song, undoingWith undoManager: UndoManager?
    ) {
        offers.open(on: undoManager)
        problems.attempt(Self.problem(of: song)) { [weak self, corrector] in
            let saving = try corrector.saving(correction, for: song)
            guard let self else {
                try corrector.save(saving)
                return
            }
            save(saving)
        }
    }

    /// Ends Undo and Redo of the changes made here, and offers no more, as
    /// the player closes: there's no song open to show what they change.
    public func close() {
        offers.close()
    }

    /// Ends Undo and Redo of the tempo of `song`, once the
    /// event under way is done, when a change of it made elsewhere is among
    /// the corrector's corrections after the first `count`: they couldn't
    /// step back past it.
    public func endUndo(ifChangedElsewhereAfter count: Int, ofSong song: SongID) {
        let since = corrector.corrections.dropFirst(count)
        guard since.contains(where: { $0.song == song && !made.contains($0.id) }) else {
            return
        }
        offers.end()
    }

    /// Saves `saving`, then plays the song with its new tempo, and offers
    /// to undo it. One that can't be saved is said, and the song stays as
    /// it was.
    private func save(_ saving: TempoCorrector.Saving) {
        problems.attempt(Self.problem(of: saving.song)) { [weak self, corrector] in
            guard let self else {
                try corrector.save(saving)
                return
            }
            let saved = try noting(saving.tempo) { try corrector.save(saving) }
            offerUndo(of: saved)
        }
    }

    /// Edit › Undo Change Song Tempo puts the tempo back.
    private func offerUndo(of saved: TempoCorrector.Saved) {
        offers.offer(Self.undoName) { [weak self] in self?.undo(saved) }
    }

    /// Puts the tempo back as it was before `saved`, then
    /// offers Redo to save it again. One that fails ends Undo and Redo
    /// here: they couldn't step past it.
    private func undo(_ saved: TempoCorrector.Saved) {
        let song = saved.saving.song
        problems.attempt(Self.problem(of: song)) { [weak self, corrector] in
            guard let self else {
                try Self.unlessChangedSince { try corrector.undo(saved) }
                return
            }
            let undone: TempoCorrector.Undone?
            do {
                undone = try Self.unlessChangedSince {
                    try noting(saved.saving.previous) { try corrector.undo(saved) }
                }
            } catch {
                offers.end()
                throw error
            }
            // Finished by Try Again rather than by Edit › Undo, Redo would
            // be registered as an undo.
            guard let undone, offers.isStepping else { return }
            offers.offer(Self.undoName) { [weak self] in self?.redo(undone) }
        }
    }

    /// Saves an undone change again, as when it was made, then offers to
    /// undo it again. One that fails ends Undo and Redo here: they
    /// couldn't step past it.
    private func redo(_ undone: TempoCorrector.Undone) {
        let saving = undone.saved.saving
        problems.attempt(Self.problem(of: saving.song)) { [weak self, corrector] in
            guard let self else {
                try Self.unlessChangedSince { try corrector.redo(undone) }
                return
            }
            let saved: TempoCorrector.Saved?
            do {
                saved = try Self.unlessChangedSince {
                    try noting(saving.tempo) { try corrector.redo(undone) }
                }
            } catch {
                offers.end()
                throw error
            }
            guard let saved else { return }
            offerUndo(of: saved)
        }
    }

    /// Does `work`, which saves `tempo` for the song, notes what it
    /// published as made here, then plays the song with `tempo`.
    private func noting<Result>(
        _ tempo: SongTempo, _ work: () throws -> Result
    ) throws -> Result {
        let published = corrector.corrections.count
        defer { made.formUnion(corrector.corrections.dropFirst(published).map(\.id)) }
        let result = try work()
        show(tempo)
        return result
    }

    /// Does `work`, an undo or a redo, unless the song changed elsewhere a
    /// moment before: that change stands, and there is nothing to do or to
    /// try again.
    @discardableResult
    private static func unlessChangedSince<Result>(
        _ work: () throws -> Result
    ) throws -> Result? {
        do {
            return try work()
        } catch TempoCorrector.Failure.changedSince {
            return nil
        }
    }

    /// What a failure to save `song`'s tempo is said as: a later save of
    /// it replaces an earlier failure, so trying again never undoes a
    /// newer change.
    private static func problem(of song: Song) -> LibraryProblems.Problem {
        .notSaved("\(song.name)'s tempo", of: song.folder)
    }
}
