import AudioEngine
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary

/// The song's lyrics, as the player shows them: imported from an .lrc
/// file, or looked up in LRCLIB when the person asks or allows it, and
/// kept in the journal for everyone. Only this lane changes them, and
/// not until they are read, as keeping some would replace the song's.
@MainActor
@Observable
final class LyricsLane {
    /// The song's identity, which the journal keeps its lyrics by.
    private let song: SongID
    /// The song's name, as a read or save that failed is said.
    private let name: String
    /// The lyrics as the journal keeps them, once read; read as none for
    /// a song without.
    private(set) var kept = JournalRead<SongLyrics?>.unread {
        didSet { place.follow(lyrics) }
    }
    /// What importing or looking lyrics up said, while it says something.
    var problem: String?
    /// Whether lyrics are being looked up now.
    var isLookingUp = false
    /// How many times a lookup was asked for again, by Try Again after
    /// whether the lyrics were removed couldn't be read: the panel looks
    /// them up again on each.
    private(set) var lookupsAskedFor = 0
    /// Whether Edit › Undo Remove Lyrics is offered for the lyrics just
    /// removed, which the panel says.
    private(set) var offersUndoRemove = false
    /// Edit › Undo and Redo of removing the lyrics, offered while the
    /// song's view shows (`PlayerView`).
    @ObservationIgnored let undo = UndoOffers()
    /// Where the song is playing, which follows the lyrics as they are
    /// read, changed or removed.
    @ObservationIgnored private let place: SongPlace
    @ObservationIgnored private let journal: Journal
    @ObservationIgnored private let problems: LibraryProblems

    /// The lyrics of `song`, called `name`, the journal keeps, saying in
    /// `problems` what fails; `place` follows them.
    init(
        song: SongID, name: String, journal: Journal, problems: LibraryProblems,
        place: SongPlace
    ) {
        self.song = song
        self.name = name
        self.place = place
        self.journal = journal
        self.problems = problems
    }

    /// The song's lyrics, if it has any and they were read.
    ///
    /// SongPlace follows this from `kept`'s didSet: a new input needs one
    /// too.
    var lyrics: SongLyrics? { kept.value.flatMap(\.self) }

    /// Reads the song's lyrics from the journal; whether it could.
    @discardableResult
    func read() -> Bool {
        let (journal, song) = (journal, song)
        return problems.attempt(.notRead("\(name)'s lyrics")) { [weak self] in
            self?.kept = .read(try journal.lyrics(of: song))
        }
    }

    /// Reads lyrics from an .lrc (or plain text) file and keeps them.
    func importLyrics(from url: URL) {
        guard mayChange else { return }
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        let text: String
        do {
            text = try String(contentsOf: url, encoding: .utf8)
        } catch {
            problem = "That file couldn't be read as text."
            return
        }
        let read = SongLyrics(lrc: text)
        guard !read.lines.isEmpty else {
            problem = "That file has no lyrics in it."
            return
        }
        keep(read)
    }

    /// Looks `asked`'s lyrics up on its own when the person allows
    /// lookups and the song has none: never over lyrics that couldn't be
    /// read, nor once the person removed them, before the lookup or
    /// since; nor over those kept since the song opened
    /// (`Journal.keepLyricsLookedUpUnasked`); and quietly, as nobody
    /// asked: a song LRCLIB lacks, or a lookup that fails, raises no
    /// problem (Look Up Lyrics says why).
    func lookUpMissing(_ asked: LyricsLookup.Song?, allowed: Bool) async {
        guard allowed, mayChange, lyrics == nil, problem == nil, !isLookingUp, let asked,
            !wereRemoved()
        else { return }
        isLookingUp = true
        defer { isLookingUp = false }
        do {
            if let found = try await LyricsLookup.practiceKit.lyrics(for: asked) {
                keepLookedUp(found, by: journal.keepLyricsLookedUpUnasked)
            }
        } catch {
            return  // unasked, so unsaid; Look Up Lyrics says what went wrong
        }
    }

    /// Asks LRCLIB for `asked`'s lyrics, by its title, artist, album and
    /// length, when the person asks (Look Up Lyrics); nil when its artist,
    /// which LRCLIB needs, is unknown.
    func lookUp(_ asked: LyricsLookup.Song?, using lookup: LyricsLookup) async {
        guard mayChange else { return }
        guard let asked else {
            problem = "This song's file doesn't name its artist, so its lyrics can't be found."
            return
        }
        isLookingUp = true
        defer { isLookingUp = false }
        problem = nil
        do {
            if let found = try await lookup.lyrics(for: asked) {
                keepLookedUp(found, by: journal.keepLyricsLookedUp)
            } else {
                problem = "LRCLIB has no lyrics for “\(asked.title)” by \(asked.artist)."
            }
        } catch LyricsLookup.Failure.busy {
            problem = "LRCLIB is busy. Try again in a minute."
        } catch {
            problem = "LRCLIB couldn't be reached. Check the internet connection."
        }
    }

    /// Removes the song's lyrics, for everyone, and marks them removed, so
    /// they aren't looked up again unasked: Edit › Undo Remove Lyrics
    /// keeps them again. Offered while redoing, it is the Undo of the
    /// Redo.
    func remove() {
        guard let removed = lyrics else { return }
        let (journal, song) = (journal, song)
        problems.attempt(.notSaved("\(name)'s lyrics")) { [weak self] in
            try journal.removeLyrics(of: song)
            self?.kept = .read(nil)
            self?.undo.offer(Self.removingName) { [weak self] in self?.putBack(removed) }
            self?.offersUndoRemove = self?.undo.isOpen ?? false
        }
    }

    /// What Edit › Undo and Redo name removing the lyrics, as the panel
    /// says it too.
    static let removingName = "Remove Lyrics"

    /// Keeps `removed` again, and offers Redo Remove Lyrics. Not over
    /// lyrics the song has now, kept in another window since, which stay,
    /// and end Undo and Redo here; nor when the journal can't be read,
    /// which the read says.
    private func putBack(_ removed: SongLyrics) {
        offersUndoRemove = false
        guard read() else {
            undo.end()
            return
        }
        guard lyrics == nil else {
            problem = "This song's lyrics were changed in another window, so they stay as they are."
            undo.end()
            return
        }
        let (journal, song) = (journal, song)
        problems.attempt(.notSaved("\(name)'s lyrics")) { [weak self] in
            // Finished by Try Again rather than by Edit › Undo, the
            // opposite would be offered as an undo: Undo ends there.
            let isStepping = self?.undo.isStepping ?? false
            try journal.keepLyrics(removed, of: song)
            guard let self else { return }
            kept = .read(removed)
            problem = nil
            if isStepping {
                undo.offer(Self.removingName) { [weak self] in self?.remove() }
            } else {
                undo.end()
            }
        }
    }

    /// Whether the lyrics may be changed: once read, as a change made
    /// before would put the few shown in place of the song's.
    private var mayChange: Bool { kept.isRead || read() }

    /// Whether the person removed the song's lyrics, as the journal keeps
    /// them; removed when that can't be read, which is said, so nothing is
    /// looked up over them.
    private func wereRemoved() -> Bool {
        let (journal, song) = (journal, song)
        let lookUpAgain: @MainActor () -> Void = { [weak self] in self?.lookupsAskedFor += 1 }
        let removed = problems.read(.notRead("\(name)'s lyrics"), readAgain: lookUpAgain) {
            try journal.lyricsWereRemoved(of: song)
        }
        return removed ?? true
    }

    /// Keeps `found`, looked up while the song showed no lyrics, by
    /// `keeping`, the journal's rule for when LRCLIB answers: lyrics it
    /// has now, imported meanwhile or kept since the song opened without
    /// them, in another window, stand and show instead, as does a removal
    /// since where the rule keeps to it. A save that failed is said in
    /// the window's notice, with Try Again.
    private func keepLookedUp(
        _ found: SongLyrics,
        by keeping: @escaping @MainActor (SongLyrics, SongID) throws -> Bool
    ) {
        guard lyrics == nil else { return }
        let (journal, song) = (journal, song)
        problems.attempt(.notSaved("\(name)'s lyrics")) { [weak self] in
            guard try keeping(found, song) else {
                self?.kept = .read(try journal.lyrics(of: song))
                return
            }
            self?.kept = .read(found)
            self?.problem = nil
            self?.offersUndoRemove = false
            self?.undo.end()
        }
    }

    /// Keeps `found` as the song's lyrics, for everyone; a save that
    /// failed is said in the window's notice, with Try Again. Undo Remove
    /// Lyrics can't put lyrics back over these.
    private func keep(_ found: SongLyrics) {
        problem = nil
        offersUndoRemove = false
        let (journal, song) = (journal, song)
        problems.attempt(.notSaved("\(name)'s lyrics")) { [weak self] in
            try journal.keepLyrics(found, of: song)
            self?.kept = .read(found)
            self?.undo.end()
        }
    }
}
