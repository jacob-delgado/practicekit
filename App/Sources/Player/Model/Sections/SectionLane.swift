import Analysis
import Audio
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary

/// The song's named parts, as the player shows and edits them: suggested
/// as it first opens, changed in place, and kept in the journal for
/// everyone; and the rig each one plays, kept beside the song. Only this
/// lane changes them, and not until they are read, as keeping the few
/// shown would remove the rest.
@MainActor
@Observable
final class SectionLane {
    /// The song's identity, which the journal keeps its sections by.
    private let song: SongID
    /// The song's folder, where the rigs are kept.
    private let folder: URL
    /// The song's name, as a read or save that failed is said.
    private let name: String
    /// The sections as the journal keeps them, once read.
    private(set) var kept = JournalRead<SongSections>.unread
    /// Which rig each section plays, and how the song switches rigs, kept
    /// beside it.
    private(set) var rigs = SectionRigs()
    @ObservationIgnored private let journal: Journal
    @ObservationIgnored private let problems: LibraryProblems
    /// The player's reads of the song's files: rigs it couldn't read are
    /// never saved over.
    @ObservationIgnored private let reads: SongFileReads

    init(song: Song, journal: Journal, problems: LibraryProblems, reads: SongFileReads) {
        self.song = song.id
        folder = song.folder
        name = song.name
        self.journal = journal
        self.problems = problems
        self.reads = reads
    }

    /// The song's named parts; none while they weren't read.
    var sections: SongSections { kept.value ?? SongSections() }

    /// Reads the sections the journal keeps; whether it could.
    @discardableResult
    func read() -> Bool {
        let (journal, song) = (journal, song)
        return problems.attempt(.notRead("\(name)'s sections")) { [weak self] in
            self?.kept = .read(try journal.sections(of: song))
        }
    }

    /// Reads the rigs kept beside the song.
    func readRigs() throws(SongFile.Failure) {
        rigs = try SectionRigs.load(from: folder)
    }

    /// Changes the sections, and keeps them in the journal for everyone;
    /// not until they are read, as keeping the rest would remove them. A
    /// section added that is the same part as one removed, within
    /// `leeway` seconds of each edge, a bar, is that one again
    /// (``Journal/setSections(_:of:leeway:at:)``). Every window's Today
    /// follows.
    func change(leeway: Double, _ change: (inout SongSections) -> Void) {
        if !kept.isRead { read() }
        let sections: SongSections
        do {
            sections = try kept.change(change)
        } catch {
            // Unread: the read that failed is said in the window's notice,
            // with Try Again, and nothing is kept over the journal's.
            return
        }
        keep { journal, song in try journal.setSections(sections, of: song, leeway: leeway) }
    }

    /// Keeps a change of the sections with `write`, then reads them as
    /// kept, as a section added may have taken the identity of one
    /// removed; and has every window read the library again: a Today
    /// planning a part removed or renamed here plans what the song has
    /// now.
    private func keep(_ write: @escaping @MainActor (Journal, SongID) throws -> Void) {
        let (journal, song) = (journal, song)
        problems.attempt(.notSaved("\(name)'s sections")) { [weak self] in
            try write(journal, song)
            self?.read()
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
        }
    }

    /// Changes the rigs the sections play and saves them beside the song;
    /// not while they couldn't be read, as saving would erase them.
    func changeRigs(_ change: (inout SectionRigs) -> Void) {
        let file = SectionRigs.url(in: folder)
        guard reads.allowsChange(to: file, .isNotMade) else { return }
        change(&rigs)
        let (rigs, folder) = (rigs, folder)
        reads.save("section rigs", ofSong: name, file: file) { try rigs.save(to: folder) }
    }

    /// A song whose sections were never found gets suggested ones,
    /// unconfirmed ("Chorus?", dashed) until the person confirms or edits
    /// them, found once, as it first opens: a person who removed every one
    /// keeps none. One found that the person has, or had and removed,
    /// keeps its identity and their name, a bar of `leeway` either way
    /// (``Journal/keepFoundSections(_:of:leeway:at:)``).
    func suggest(from stems: [Stem: AudioSamples], leeway: Double) async {
        guard kept.isRead, !wereFound() else { return }
        let suggestions = await Task.detached(priority: .utility) {
            SectionFinder.suggest(
                harmony: [stems[.bass], stems[.other]].compactMap { $0 },
                layers: Stem.allCases.compactMap { stems[$0] })
        }.value
        let found = suggestions.map {
            SongSection(name: $0.name, start: $0.start, end: $0.end, isConfirmed: false)
        }
        keep { journal, song in try journal.keepFoundSections(found, of: song, leeway: leeway) }
    }

    /// Whether the song's sections were ever found, or that couldn't be
    /// read: then none are found over them this visit, and Try Again
    /// reads the sections shown again; the song's next opening finds them.
    private func wereFound() -> Bool {
        let (journal, song) = (journal, song)
        let readAgain: @MainActor () -> Void = { [weak self] in self?.read() }
        let found = problems.read(.notRead("\(name)'s sections"), readAgain: readAgain) {
            try journal.sectionsWereFound(of: song)
        }
        return found ?? true
    }
}

#if DEBUG
    extension SectionLane {
        /// Shows `rigs` as the song's, never saved: for previews, whose
        /// sample songs keep no files beside them.
        func previewing(_ rigs: SectionRigs) {
            self.rigs = rigs
        }
    }
#endif
