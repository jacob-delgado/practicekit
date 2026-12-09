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
final class TempoCorrector {
    /// A change to a song's tempo, worked out from its files as saved and
    /// kept as it is, so trying again after a failure saves the same
    /// change rather than applying it twice.
    struct Saving {
        let song: Song
        /// The song's info as it was saved before.
        let previous: SongInfo
        /// The info with its tempo changed.
        let info: SongInfo
        /// The keys goals and reviews name the song and its parts by.
        let items: Set<String>

        /// How the full speed changes; nil when it stays (confirmed as
        /// found), so no run moves.
        var change: FullSpeedChange? {
            guard let old = previous.fullSpeedBPM, let new = info.fullSpeedBPM else { return nil }
            return FullSpeedChange(from: old, to: new)
        }
    }

    /// A song's full speed corrected and its runs moved: for what keeps a
    /// run's tempo in memory (a session's first runs) to move it too.
    struct Correction: Equatable {
        /// Tells one correction from the next, of the same song and change.
        let id = UUID()
        let songPath: String
        let change: FullSpeedChange
    }

    /// The last correction saved; nil before any.
    private(set) var lastCorrection: Correction?

    /// Why a tempo couldn't be saved.
    enum Failure: Error {
        /// The journal isn't open, so the runs at the old tempo can't move.
        case journalNotOpened
        /// The correction needs a tempo the song, as saved, hasn't got.
        case noTempoToCorrect
    }

    /// A song whose new tempo is saved but whose runs couldn't be moved
    /// nor its old info put back.
    private struct Disagreeing {
        /// The info its runs are still at: the next change to its tempo
        /// starts from it, so the runs end up agreeing with what's saved.
        let previous: SongInfo
        /// When the new tempo was saved: runs played since are at it
        /// already, so they don't move. The app quitting first leaves the
        /// runs at the old tempo until it's changed again.
        let since: Date
    }

    /// The songs whose runs disagree with their tempo, by the song's path.
    @ObservationIgnored private var disagreeing: [String: Disagreeing] = [:]

    /// A tempo saved, and what it moved, for Undo to put back.
    struct Saved {
        let saving: Saving
        /// The runs and goals moved, as they were; nil when none moved.
        let moved: MovedTempos?
    }

    @ObservationIgnored private let journal: Journal?

    /// Corrects tempos in `journal`'s runs and goals; with none (it didn't
    /// open), a tempo can only be confirmed as it is.
    init(journal: Journal?) {
        self.journal = journal
    }

    /// Whether a tempo can be corrected: only with the journal open, since
    /// the runs at the old tempo must move with it. Confirming one as it is
    /// moves none.
    var canCorrect: Bool { journal != nil }

    /// `song`'s tempo corrected by `correction`, or confirmed as it is when
    /// nil, from its info and sections as saved now: another window may
    /// have changed them since `song` was read. Info that can't be read
    /// throws, so a save never writes over what's there with nothing.
    func saving(_ correction: TempoCorrection?, for song: Song) throws -> Saving {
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
        return Saving(
            song: song, previous: disagreeing[song.relativePath]?.previous ?? saved, info: info,
            items: try items(of: song))
    }

    /// What a correction of `song`'s tempo moves, said before one is
    /// chosen: everyone's best clean run on it, and how many runs and
    /// tempo goals move. Nil while the journal isn't open.
    struct Moves: Equatable {
        /// The best clean run's tempo; nil with no clean run.
        let bestClean: Int?
        /// The runs with a tempo, and the tempo goals.
        let moved: Int
    }

    func moves(ofSong song: Song) throws -> Moves? {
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
    /// tempo and its runs the old, for Try Again to make them agree.
    @discardableResult
    func save(_ saving: Saving) throws -> Saved {
        let path = saving.song.relativePath
        let movesBefore = disagreeing[path]?.since ?? .now
        var moved: MovedTempos?
        do {
            try saving.info.save(to: SongInfo.url(in: saving.song.folder), over: saving.previous) {
                guard let change = saving.change else { return }
                guard let journal else { throw Failure.journalNotOpened }
                moved = try journal.rescaleTempos(
                    ofSong: path, items: saving.items, by: change, recordedBefore: movesBefore)
            }
        } catch is SongInfo.Disagreement {
            disagreeing[path] =
                disagreeing[path] ?? Disagreeing(previous: saving.previous, since: .now)
            throw LibraryProblems.PartlySaved(
                saved: "\(saving.song.name)'s new tempo",
                notDone: "move the runs played at its old tempo to match")
        }
        disagreeing[path] = nil
        changed(saving.song, by: saving.change)
        return Saved(saving: saving, moved: moved)
    }

    /// Puts `saved`'s song back at the tempo it had, estimated again if it
    /// was, and its runs and goals as they were. Both are put back or
    /// neither.
    func undo(_ saved: Saved) throws {
        let saving = saved.saving
        try saving.previous.putBack(to: SongInfo.url(in: saving.song.folder), over: saving.info) {
            guard let moved = saved.moved else { return }
            guard let journal else { throw Failure.journalNotOpened }
            try journal.restoreTempos(moved)
        }
        changed(
            saving.song, by: saving.change.flatMap { FullSpeedChange(from: $0.new, to: $0.old) })
    }

    /// Says `song`'s tempo changed: every window reads the library again,
    /// and what keeps runs in memory moves them by `change`.
    private func changed(_ song: Song, by change: FullSpeedChange?) {
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
        if let change { lastCorrection = Correction(songPath: song.relativePath, change: change) }
    }
}
