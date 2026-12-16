import Foundation
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary

/// Saves a song's tempo, confirmed or corrected, everywhere it counts: in
/// the song's info beside it and, for everyone, in the journal's runs and
/// tempo goals at the old tempo, which move with it, so a run at half the
/// old tempo is still half speed. The library is then read again, so
/// every window's player, Progress, the Journal and reports measure
/// against the new tempo. Shared with the player through the environment.
@MainActor
@Observable
public final class TempoCorrector {
    /// A change to a song's tempo, worked out from its files as saved and
    /// kept as it is, so trying again after a failure saves the same
    /// change rather than applying it twice.
    public struct Saving {
        /// The song whose tempo changes.
        public let song: Song
        /// The song's info as it was saved before.
        public let previous: SongInfo
        /// The info with its tempo changed.
        public let info: SongInfo
        /// The keys goals and reviews name the song and its parts by.
        let items: Set<String>

        /// How the full speed changes; nil when it stays (confirmed as
        /// found), so no run moves.
        public var change: FullSpeedChange? {
            guard let old = previous.fullSpeedBPM, let new = info.fullSpeedBPM else { return nil }
            return FullSpeedChange(from: old, to: new)
        }
    }

    /// A change to a song's tempo saved, partly saved or undone: for what
    /// keeps a run's tempo in memory (a session's first runs) to move it
    /// too, and for an undo of an older change of the song to go, as what
    /// it would put back is gone.
    public struct Correction: Equatable {
        /// Tells one change from the next, of the same song and tempos.
        public let id = UUID()
        /// The song changed, by its path in the library.
        public let songPath: String
        /// How this change moved the runs; nil when none moved (a tempo
        /// confirmed, or saved without its runs, which move later as a
        /// change of their own).
        public let move: Move?
        /// The change this one undoes, whose runs were put back exactly
        /// as they were; nil for a change made.
        public let undoing: UUID?
    }

    /// Runs moved by a change of full speed: those played before a time.
    public struct Move: Equatable {
        /// How the full speed changed.
        public let change: FullSpeedChange
        /// Runs played since were at the new tempo already.
        public let playedBefore: Date
    }

    /// Every change of a song's tempo published, oldest first: each saved,
    /// partly saved or undone. Only ever added to, so what keeps a run's
    /// tempo outside the journal reads every change, never only the last.
    public private(set) var corrections: [Correction] = []

    /// Each song's changes that Undo can put back, by its path, oldest
    /// first: the last one, and once it is undone the one before it.
    @ObservationIgnored private var undoable: [String: [UUID]] = [:]
    /// Each song's undos that Redo can save again, by its path, the last
    /// undone last. Any other change of the song ends them.
    @ObservationIgnored private var redoable: [String: [UUID]] = [:]

    /// Why a tempo couldn't be saved.
    public enum Failure: Error {
        /// The journal isn't open, so the runs at the old tempo can't move.
        case journalNotOpened
        /// The correction needs a tempo the song, as saved, hasn't got.
        case noTempoToCorrect
        /// The song's tempo changed since, so an undo or redo of an older
        /// change has nothing left to put back; or a change partly saved
        /// waits to be finished.
        case changedSince
    }

    /// A song whose tempo is saved, changed or put back by an undo, but
    /// whose runs couldn't follow nor its info be put back as it was. Try
    /// Again makes the runs follow, and so does any other change of the
    /// song first, so a change always moves them from the tempo saved.
    private struct Disagreeing {
        /// How the runs follow the tempo saved.
        enum Following {
            /// A change saved: its runs move with it.
            case moving(Saving)
            /// A change undone: the runs it moved are put back.
            case puttingBack(Saved)
        }

        let following: Following
        /// When the tempo was saved: runs played since are at it already,
        /// so they don't move with it. The app quitting first leaves the
        /// runs at the old tempo until it's changed again.
        let since: Date

        /// The song.
        var path: String {
            switch following {
            case .moving(let saving): saving.song.relativePath
            case .puttingBack(let saved): saved.saving.song.relativePath
            }
        }

        /// Whether `other` is this change again (Try Again).
        func isSaving(_ other: Saving) -> Bool {
            guard case .moving(let saving) = following else { return false }
            return saving.previous == other.previous && saving.info == other.info
        }

        /// Whether undoing `saved` is this undo again (Try Again).
        func isUndoing(_ saved: Saved) -> Bool {
            guard case .puttingBack(let undoing) = following else { return false }
            return undoing.correction.id == saved.correction.id
        }
    }

    /// The songs whose runs disagree with their tempo, by the song's path.
    @ObservationIgnored private var disagreeing: [String: Disagreeing] = [:]

    /// A tempo saved, and what it moved, for Undo to put back.
    public struct Saved {
        /// The change saved.
        public let saving: Saving
        /// The runs and goals moved, as they were; nil when none moved.
        let moved: MovedTempos?
        /// The change published for it.
        public let correction: Correction
    }

    /// A tempo change undone, for Redo to save again.
    public struct Undone {
        /// The change undone.
        public let saved: Saved
        /// The change published for the undo.
        public let correction: Correction
    }

    @ObservationIgnored private let journal: Journal?
    /// Says a song's tempo changed, for every window to read the library
    /// again.
    @ObservationIgnored private let announce: @MainActor () -> Void

    /// Corrects tempos in `journal`'s runs and goals; with none (it didn't
    /// open), a tempo can only be confirmed as it is. `announce` is told
    /// of each change, a partly saved or undone one too.
    public init(journal: Journal?, announce: @escaping @MainActor () -> Void = {}) {
        self.journal = journal
        self.announce = announce
    }

    /// Whether a tempo can be corrected: only with the journal open, since
    /// the runs at the old tempo must move with it. Confirming one as it is
    /// moves none.
    public var canCorrect: Bool { journal != nil }

    /// `song`'s tempo corrected by `correction`, or confirmed as it is when
    /// nil, from its info and sections as saved now: another window may
    /// have changed them since `song` was read. Info that can't be read
    /// throws, so a save never writes over what's there with nothing.
    public func saving(_ correction: TempoCorrection?, for song: Song) throws -> Saving {
        let saved = try SongInfo.read(inSongFolder: song.folder)
        let info: SongInfo
        if let correction {
            guard let corrected = saved.correctingTempo(correction) else {
                throw Failure.noTempoToCorrect
            }
            info = corrected
        } else {
            info = saved.confirmingTempo()
        }
        return Saving(song: song, previous: saved, info: info, items: try items(of: song))
    }

    /// What a correction of `song`'s tempo moves, said before one is
    /// chosen: everyone's best clean run on it, and how many runs and
    /// tempo goals move. Nil while the journal isn't open.
    public struct Moves: Equatable {
        /// The best clean run's tempo; nil with no clean run.
        public let bestClean: Int?
        /// The runs with a tempo, and the tempo goals.
        public let moved: Int

        /// `moved` runs and goals, the best clean one at `bestClean`.
        public init(bestClean: Int?, moved: Int) {
            self.bestClean = bestClean
            self.moved = moved
        }
    }

    /// What a correction of `song`'s tempo would move; nil while the
    /// journal isn't open.
    public func moves(ofSong song: Song) throws -> Moves? {
        guard let journal else { return nil }
        let items = try items(of: song)
        return Moves(
            bestClean: try journal.bestCleanTempo(ofSongAt: song.relativePath, items: items),
            moved: try journal.tempoValuesMoved(bySongAt: song.relativePath, items: items))
    }

    /// The keys goals and reviews name the song and its parts by.
    private func items(of song: Song) throws -> Set<String> {
        let sections = try SongSections.load(from: song.folder)
        return Set(
            [PracticeItem.song(path: song.relativePath).key]
                + sections.all.map { PracticeItem.section(id: $0.id.uuidString).key })
    }

    /// Saves `saving`: the song's info, and the journal's runs and goals at
    /// the old tempo moved with it. Both are saved or neither; when the
    /// info can't be put back either, the failure says the song has its new
    /// tempo and its runs the old, for Try Again to make them agree. A
    /// change partly saved before is finished first, as a step of its own:
    /// when it can't be, nothing of this one is saved. Undo can put the
    /// change back (``undo(_:)``), and Redo of the song's changes undone
    /// before ends.
    @discardableResult
    public func save(_ saving: Saving) throws -> Saved {
        let saved = try saveChange(saving)
        noteSaved(saved, redoing: nil)
        return saved
    }

    /// Saves `saving` as ``save(_:)`` says, but for Undo and Redo.
    private func saveChange(_ saving: Saving) throws -> Saved {
        let path = saving.song.relativePath
        if let pending = disagreeing[path] {
            guard !pending.isSaving(saving) else { return try saveAgain(pending, saving) }
            try finish(pending)
        }
        let movesBefore = Date.now
        var moved: MovedTempos?
        do {
            try saving.info.save(to: SongInfo.url(in: saving.song.folder), over: saving.previous) {
                moved = try moveRuns(of: saving, playedBefore: movesBefore)
            }
        } catch is SongInfo.Disagreement {
            disagreeing[path] = Disagreeing(following: .moving(saving), since: movesBefore)
            forgetUndo(ofSongAt: path)
            publish(Correction(songPath: path, move: nil, undoing: nil))
            throw Self.partlySaved(saving)
        }
        let move = saving.change.map { Move(change: $0, playedBefore: movesBefore) }
        let correction = publish(Correction(songPath: path, move: move, undoing: nil))
        return Saved(saving: saving, moved: moved, correction: correction)
    }

    /// Try Again of `saving`, partly saved (`pending`): its tempo is
    /// saved already, so only its runs move. While they still can't, it is
    /// still partly saved.
    private func saveAgain(_ pending: Disagreeing, _ saving: Saving) throws -> Saved {
        let finished: (moved: MovedTempos?, correction: Correction)
        do {
            finished = try finish(pending)
        } catch {
            throw Self.partlySaved(saving)
        }
        return Saved(saving: saving, moved: finished.moved, correction: finished.correction)
    }

    /// Makes the runs of `pending`, a change or an undo partly saved,
    /// follow its tempo, those played before it was saved, and says so.
    @discardableResult
    private func finish(
        _ pending: Disagreeing
    ) throws -> (moved: MovedTempos?, correction: Correction) {
        switch pending.following {
        case .moving(let saving):
            let moved = try moveRuns(of: saving, playedBefore: pending.since)
            disagreeing[pending.path] = nil
            let move = saving.change.map { Move(change: $0, playedBefore: pending.since) }
            let correction = Correction(songPath: pending.path, move: move, undoing: nil)
            return (moved, publish(correction))
        case .puttingBack(let saved):
            try putRunsBack(of: saved, playedBefore: pending.since)
            disagreeing[pending.path] = nil
            return (nil, publishUndo(of: saved, at: pending.since))
        }
    }

    /// The song has `saving`'s tempo, but its runs couldn't be moved.
    private static func partlySaved(_ saving: Saving) -> LibraryProblems.PartlySaved {
        LibraryProblems.PartlySaved(
            saved: "\(saving.song.name)'s new tempo",
            notDone: "move the runs played at its old tempo to match")
    }

    /// Moves the journal's runs and goals by `saving`'s change, those
    /// played or set before `date`; nil when it changes no full speed.
    private func moveRuns(of saving: Saving, playedBefore date: Date) throws -> MovedTempos? {
        guard let change = saving.change else { return nil }
        guard let journal else { throw Failure.journalNotOpened }
        return try journal.rescaleTempos(
            ofSong: saving.song.relativePath, items: saving.items, by: change,
            recordedBefore: date)
    }

}

/// Undo and Redo: each song's changes put back one at a time, and saved
/// again.
extension TempoCorrector {
    /// Puts `saved`'s song back at the tempo it had, estimated again if it
    /// was, and its runs and goals as they were. Both are put back or
    /// neither; when the info can't be put back as it was either, the
    /// failure says the song has its old tempo and its runs the new, for
    /// Try Again to make them agree. The song's last change standing can
    /// be undone, and then the one before it: once the song changed
    /// otherwise since, ``Failure/changedSince``. Redo saves the change
    /// again (``redo(_:)``).
    public func undo(_ saved: Saved) throws -> Undone {
        let saving = saved.saving
        let path = saving.song.relativePath
        if let pending = disagreeing[path], pending.isUndoing(saved) {
            return try undoAgain(pending, saved)
        }
        guard canUndo(saved) else { throw Failure.changedSince }
        let putBackAt = Date.now
        do {
            try saving.previous.putBack(
                to: SongInfo.url(in: saving.song.folder), over: saving.info
            ) {
                try putRunsBack(of: saved, playedBefore: putBackAt)
            }
        } catch is SongInfo.Disagreement {
            disagreeing[path] = Disagreeing(following: .puttingBack(saved), since: putBackAt)
            forgetUndo(ofSongAt: path)
            publish(Correction(songPath: path, move: nil, undoing: nil))
            throw Self.partlyUndone(saving)
        }
        let correction = publishUndo(of: saved, at: putBackAt)
        undoable[path]?.removeLast()
        redoable[path, default: []].append(correction.id)
        return Undone(saved: saved, correction: correction)
    }

    /// Try Again of undoing `saved`, partly done (`pending`): its tempo is
    /// put back already, so only its runs follow. While they still can't,
    /// it is still partly done.
    private func undoAgain(_ pending: Disagreeing, _ saved: Saved) throws -> Undone {
        let finished: (moved: MovedTempos?, correction: Correction)
        do {
            finished = try finish(pending)
        } catch {
            throw Self.partlyUndone(saved.saving)
        }
        return Undone(saved: saved, correction: finished.correction)
    }

    /// Puts back the runs and goals `saved` moved, and moves those played
    /// or set since, before `date`, back by its change.
    private func putRunsBack(of saved: Saved, playedBefore date: Date) throws {
        guard let moved = saved.moved else { return }
        guard let journal else { throw Failure.journalNotOpened }
        try journal.restoreTempos(moved, recordedBefore: date)
    }

    /// Says `saved` was undone, its tempo put back at `date`.
    private func publishUndo(of saved: Saved, at date: Date) -> Correction {
        let back = saved.saving.change.flatMap { FullSpeedChange(from: $0.new, to: $0.old) }
        return publish(
            Correction(
                songPath: saved.saving.song.relativePath,
                move: back.map { Move(change: $0, playedBefore: date) },
                undoing: saved.correction.id))
    }

    /// The song has its tempo as it was before `saving`, but its runs
    /// couldn't be moved back.
    private static func partlyUndone(_ saving: Saving) -> LibraryProblems.PartlySaved {
        LibraryProblems.PartlySaved(
            saved: "\(saving.song.name)'s tempo as it was", notDone: "move its runs back to match")
    }

    /// Saves the change `undone` put back again, as ``save(_:)`` does.
    /// The song's last undo can be redone, and then the one before it:
    /// once the song changed otherwise since, ``Failure/changedSince``. A
    /// redo partly saved is tried again here too.
    @discardableResult
    public func redo(_ undone: Undone) throws -> Saved {
        let saving = undone.saved.saving
        let isTryAgain = disagreeing[saving.song.relativePath]?.isSaving(saving) == true
        guard isTryAgain || canRedo(undone) else { throw Failure.changedSince }
        let saved = try saveChange(saving)
        noteSaved(saved, redoing: isTryAgain ? nil : undone)
        return saved
    }

    /// Whether Undo can put `saved` back: it is the last of its song's
    /// changes still standing, and none waits to be finished.
    private func canUndo(_ saved: Saved) -> Bool {
        let path = saved.saving.song.relativePath
        return disagreeing[path] == nil && undoable[path]?.last == saved.correction.id
    }

    /// Whether Redo can save again what `undone` put back: it is its
    /// song's last undo, nothing changed it since, and no change waits to
    /// be finished.
    private func canRedo(_ undone: Undone) -> Bool {
        let path = undone.saved.saving.song.relativePath
        return disagreeing[path] == nil && redoable[path]?.last == undone.correction.id
    }

    /// Offers `saved` to Undo. Redoing `undone` takes it off Redo; any
    /// other change of the song ends Redo.
    private func noteSaved(_ saved: Saved, redoing undone: Undone?) {
        let path = saved.saving.song.relativePath
        if let undone, redoable[path]?.last == undone.correction.id {
            redoable[path]?.removeLast()
        } else {
            redoable[path] = nil
        }
        undoable[path, default: []].append(saved.correction.id)
    }

    /// Ends Undo and Redo of the song at `path`: what they would put back
    /// is gone.
    private func forgetUndo(ofSongAt path: String) {
        undoable[path] = nil
        redoable[path] = nil
    }

    /// Says a song's tempo changed: every window reads the library again,
    /// and what keeps runs outside the journal moves them.
    @discardableResult
    private func publish(_ correction: Correction) -> Correction {
        announce()
        corrections.append(correction)
        return correction
    }
}
