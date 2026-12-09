import Foundation
import Journal
import Library
import Observation
import Practice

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
        /// A change partly saved before whose runs moved first; nil when
        /// none was waiting.
        public internal(set) var finishing: Move?
        /// How this change moved the runs; nil when none moved (a tempo
        /// confirmed, or saved without its runs).
        public internal(set) var move: Move?
        /// The change this one undoes, whose runs were put back exactly
        /// as they were; nil for a change made.
        public internal(set) var undoing: UUID?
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

    /// The last change published, saved, partly saved or undone; nil
    /// before any.
    public var lastCorrection: Correction? { corrections.last }
    /// The last change of each song, by its path: only that one can be
    /// undone, or redone once undone.
    @ObservationIgnored private var latest: [String: UUID] = [:]

    /// Why a tempo couldn't be saved.
    public enum Failure: Error {
        /// The journal isn't open, so the runs at the old tempo can't move.
        case journalNotOpened
        /// The correction needs a tempo the song, as saved, hasn't got.
        case noTempoToCorrect
        /// The song's tempo changed since, so an undo or redo of an older
        /// change has nothing left to put back.
        case changedSince
    }

    /// A song whose new tempo is saved but whose runs couldn't be moved
    /// nor its old info put back.
    private struct Disagreeing {
        /// The change partly saved: Try Again saves it again, and any
        /// other change of the song moves its runs first, so a change
        /// always moves them from one tempo.
        let saving: Saving
        /// When the new tempo was saved: runs played since are at it
        /// already, so they don't move with it. The app quitting first
        /// leaves the runs at the old tempo until it's changed again.
        let since: Date

        /// Whether `other` is this change again (Try Again).
        func isSaving(_ other: Saving) -> Bool {
            saving.previous == other.previous && saving.info == other.info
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
    /// change partly saved before is finished first.
    @discardableResult
    public func save(_ saving: Saving) throws -> Saved {
        let path = saving.song.relativePath
        let pending = disagreeing[path]
        let isTryAgain = pending?.isSaving(saving) == true
        let movesBefore = (isTryAgain ? pending?.since : nil) ?? .now
        var correction = Correction(songPath: path)
        var moved: MovedTempos?
        do {
            try saving.info.save(to: SongInfo.url(in: saving.song.folder), over: saving.previous) {
                if let pending, !isTryAgain {
                    // The runs from before the change partly saved move to
                    // it first, so this one moves them all from one tempo.
                    correction.finishing = try move(pending.saving, playedBefore: pending.since)
                    disagreeing[path] = nil
                }
                moved = try moveRuns(of: saving, playedBefore: movesBefore)
            }
        } catch is SongInfo.Disagreement {
            if disagreeing[path] == nil {
                disagreeing[path] = Disagreeing(saving: saving, since: .now)
            }
            publish(correction)
            throw LibraryProblems.PartlySaved(
                saved: "\(saving.song.name)'s new tempo",
                notDone: "move the runs played at its old tempo to match")
        } catch {
            // A change partly saved before may have finished even so.
            if correction.finishing != nil { publish(correction) }
            throw error
        }
        disagreeing[path] = nil
        correction.move = saving.change.map { Move(change: $0, playedBefore: movesBefore) }
        return Saved(saving: saving, moved: moved, correction: publish(correction))
    }

    /// Moves `saving`'s runs played before `date`, saying how; nil when
    /// its full speed doesn't change.
    private func move(_ saving: Saving, playedBefore date: Date) throws -> Move? {
        guard try moveRuns(of: saving, playedBefore: date) != nil, let change = saving.change else {
            return nil
        }
        return Move(change: change, playedBefore: date)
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

    /// Puts `saved`'s song back at the tempo it had, estimated again if it
    /// was, and its runs and goals as they were. Both are put back or
    /// neither. Only the song's last change can be undone: once it changed
    /// again, in any window, ``Failure/changedSince``; Redo saves the
    /// change again (``save(_:)``).
    public func undo(_ saved: Saved) throws -> Undone {
        let saving = saved.saving
        let path = saving.song.relativePath
        guard isLatest(saved.correction) else { throw Failure.changedSince }
        try saving.previous.putBack(to: SongInfo.url(in: saving.song.folder), over: saving.info) {
            guard let moved = saved.moved else { return }
            guard let journal else { throw Failure.journalNotOpened }
            try journal.restoreTempos(moved)
        }
        let back = saving.change.flatMap { FullSpeedChange(from: $0.new, to: $0.old) }
        let correction = publish(
            Correction(
                songPath: path, move: back.map { Move(change: $0, playedBefore: .now) },
                undoing: saved.correction.id))
        return Undone(saved: saved, correction: correction)
    }

    /// Whether `correction` is its song's last change, so Undo or Redo
    /// can act on it.
    public func isLatest(_ correction: Correction) -> Bool {
        latest[correction.songPath] == correction.id && disagreeing[correction.songPath] == nil
    }

    /// Says a song's tempo changed: every window reads the library again,
    /// what keeps runs in memory moves them, and an undo of an older change
    /// of the song goes.
    @discardableResult
    private func publish(_ correction: Correction) -> Correction {
        announce()
        latest[correction.songPath] = correction.id
        corrections.append(correction)
        return correction
    }
}
