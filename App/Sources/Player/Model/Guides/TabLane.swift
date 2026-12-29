import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary
import Tabs

/// The song's tab, as the player shows it: imported from a Guitar Pro 7/8
/// or MusicXML file kept beside the song, one part of it, laid over the
/// song from where bar 1 starts. The journal keeps which tab is the
/// song's and where it lies, for everyone, and the part each person
/// shows in their setup of the song.
@MainActor
@Observable
final class TabLane {
    /// The song's folder, where the tab's file is kept.
    let folder: URL
    /// The song's identity, which the journal keeps its tab by.
    private let song: SongID
    /// The song's name, as a save that failed is said.
    private let name: String
    /// The song's tab, as the journal keeps it; nil with none.
    private(set) var adopted: AdoptedTab?
    /// The part the person chose, for the tab it was chosen from.
    private var chosen: ChosenPart?
    /// The file's parts.
    private(set) var parts: [Tab] = []
    /// The part chosen, laid over the song.
    private(set) var sync: TabSync?
    /// Whether the tab shows under the waveform (View › Show Tab).
    var isShown = false
    /// Whether a tab file is being chosen to import (Song › Import Tab…).
    var isChoosingFile = false
    /// What went wrong, while it says something.
    private(set) var problem: String?
    /// The tab just removed, while Edit › Undo can bring it back: where
    /// its file went, which the panel says where the Trash wouldn't take
    /// it.
    private(set) var removal: SongTab.Removal?
    /// Whether Edit › Undo Remove Tab is offered for the tab just
    /// removed, which the panel says: while the song's view shows.
    var offersUndoRemove: Bool { removal != nil && undo.isOpen }
    /// Moves the tab's file to the Trash, returning where it went: the
    /// app's (``AppTrash``); a preview's own, never the Mac's.
    @ObservationIgnored var trash: (URL) throws -> URL = AppTrash.moveItem
    /// Edit › Undo and Redo of removing the tab, offered while the song's
    /// view shows (`PlayerView`).
    @ObservationIgnored let undo = UndoOffers()
    @ObservationIgnored private let journal: Journal
    @ObservationIgnored private let problems: LibraryProblems
    /// The person practicing, whose part this is; nil while nobody is,
    /// when a part chosen shows for this visit only.
    @ObservationIgnored private let person: Person?
    /// Where the person's reads and saves that fail are said.
    @ObservationIgnored private let practicing: LibraryProblems.Owner?
    /// The song's beats in seconds, which the tab follows.
    var beats: [Double] = [] {
        didSet { place() }
    }

    /// The tab of `song` the journal keeps, saying in `problems` what
    /// fails, and the part of it `person` shows, their failures said as
    /// `practicing`'s.
    init(
        song: Song, journal: Journal, problems: LibraryProblems, person: Person?,
        practicing: LibraryProblems.Owner?
    ) {
        folder = song.folder
        self.song = song.id
        name = song.name
        adopted = song.facts.tab
        self.journal = journal
        self.problems = problems
        self.person = person
        self.practicing = practicing
    }

    /// Reads the tab's file and the part of it the person chose.
    func read() {
        readParts()
        readPart()
        place()
    }

    /// The part shown, by its position: the one chosen of this tab, else
    /// the first.
    var part: Int {
        guard let adopted, let chosen, chosen.tabID == adopted.id else { return 0 }
        return chosen.part
    }

    /// The part shown.
    var tab: Tab? {
        parts.indices.contains(part) ? parts[part] : nil
    }

    /// Follows `tab`, the song's as the journal now keeps it, changed in
    /// another window: another tab's file is read.
    func follow(_ tab: AdoptedTab?) {
        guard tab != adopted else { return }
        let isAnother = tab?.id != adopted?.id
        adopted = tab
        removal = nil
        if isAnother { readParts() }
        place()
    }

    /// Imports the tab file at `url`, bar 1 on the song's first beat, its
    /// first part shown: the song's tab from now on, for everyone.
    func importTab(from url: URL) {
        let opened: OpenedTabFile
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer { if isAccessing { url.stopAccessingSecurityScopedResource() } }
        do {
            opened = try OpenedTabFile(Data(contentsOf: url), named: url.lastPathComponent)
        } catch let failure as TabFile.Failure {
            problem = Self.describe(failure)
            return
        } catch {
            problem = "That file couldn't be read."
            return
        }
        let tab = AdoptedTab(startSeconds: beats.first ?? 0)
        let (journal, song, folder, replaced) = (journal, song, folder, adopted)
        problems.attempt(.notSaved("\(name)'s tab")) { [weak self] in
            try SongTab.adopt(opened, as: tab, replacing: replaced, in: folder) {
                try journal.setTab(tab, ofSong: song)
            }
            self?.show(tab, parts: opened.parts)
            // Undo Remove Tab can't put a tab back over this one.
            self?.undo.end()
        }
    }

    /// Shows part `index` of the file, and keeps it as the part the
    /// person shows of this tab.
    func choosePart(_ index: Int) {
        guard let adopted, parts.indices.contains(index) else { return }
        chosen = ChosenPart(tabID: adopted.id, part: index)
        place()
        guard let person else { return }
        let (journal, song) = (journal, song)
        problems.owned(by: practicing).attempt(.notSaved("\(name)'s tab part")) {
            try journal.setTabPart(index, ofTab: adopted.id, of: song, for: person)
        }
    }

    /// Reads the part of the song's tab the person shows: the first, while
    /// nobody practices.
    private func readPart() {
        guard let person, let adopted else {
            chosen = nil
            return
        }
        let (journal, song, owned) = (journal, song, problems.owned(by: practicing))
        owned.attempt(.notRead("\(name)'s tab part")) { [weak self] in
            let part = try journal.tabPart(of: song, for: person)
            self?.chosen = ChosenPart(tabID: adopted.id, part: part)
            self?.place()
        }
    }

    /// Bar 1 starts at `time` in the song.
    func startBar1(at time: Double) {
        move { $0.startSeconds = max(time, 0) }
    }

    /// The song's beats to each of the tab's quarter notes.
    func setBeatsPerQuarter(_ beats: Double) {
        move { $0.beatsPerQuarter = beats }
    }

    /// Removes the song's tab, for everyone, its file to the Trash: Edit ›
    /// Undo Remove Tab puts it back. Offered while redoing, it is the Undo
    /// of the Redo.
    func remove() {
        guard let tab = adopted else { return }
        let (journal, song, folder, trash) = (journal, song, folder, trash)
        problems.attempt(.notSaved("\(name)'s tab")) { [weak self] in
            let removal = try SongTab.remove(tab, from: folder, trash: trash) {
                try journal.setTab(nil, ofSong: song)
            }
            self?.show(nil, parts: [])
            self?.removal = removal
            self?.undo.offer(Self.removingName) { [weak self] in
                self?.putBack(tab, from: removal)
            }
        }
    }

    /// What Edit › Undo and Redo name removing the tab, as the panel
    /// says it too.
    static let removingName = "Remove Tab"

    /// Puts back `tab`, removed, its file from where `removal` left it,
    /// and offers Redo Remove Tab. Not over a tab imported in another
    /// window since, which stays, nor once its file left the Trash, which
    /// is said; either ends Undo and Redo here.
    private func putBack(_ tab: AdoptedTab, from removal: SongTab.Removal) {
        guard adopted == nil else {
            problem = "This song's tab was changed in another window, so it stays as it is."
            undo.end()
            return
        }
        let (journal, song, folder) = (journal, song, folder)
        problems.attempt(.notSaved("\(name)'s tab")) { [weak self] in
            // Finished by Try Again rather than by Edit › Undo, the
            // opposite would be offered as an undo: Undo ends there.
            let isStepping = self?.undo.isStepping ?? false
            let putBack = try SongTab.putBack(tab, from: removal, in: folder) {
                try journal.setTab(tab, ofSong: song)
            }
            guard let self else { return }
            self.removal = nil
            guard putBack == .putBack else {
                problem = "The tab's file is no longer in the Trash, so it can't come back."
                undo.end()
                return
            }
            adopted = tab
            readParts()
            place()
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
            if isStepping {
                undo.offer(Self.removingName) { [weak self] in self?.remove() }
            } else {
                undo.end()
            }
        }
    }

    /// Lays the tab over the song again as `edit` changes it, kept in the
    /// journal for everyone.
    private func move(_ edit: (inout AdoptedTab) -> Void) {
        guard var tab = adopted else { return }
        edit(&tab)
        let (journal, song) = (journal, song)
        problems.attempt(.notSaved("\(name)'s tab")) { [weak self] in
            try journal.setTab(tab, ofSong: song)
            self?.show(tab, parts: self?.parts ?? [])
        }
    }

    /// Shows `tab`, kept, with its `parts`, and has the library read the
    /// song again, so every window's player follows.
    private func show(_ tab: AdoptedTab?, parts: [Tab]) {
        adopted = tab
        self.parts = parts
        problem = nil
        removal = nil
        place()
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }

    /// Reads the parts of the tab's file, saying a file that couldn't be.
    private func readParts() {
        problem = nil
        guard let adopted else {
            parts = []
            return
        }
        do {
            parts = try SongTab.parts(of: adopted, in: folder)
        } catch {
            parts = []
            problem =
                "The tab beside the song couldn't be read. Choose Import Tab Again… to bring it in again."
        }
    }

    private func place() {
        guard let tab, let adopted else {
            sync = nil
            return
        }
        sync = TabSync(
            tab: tab, start: adopted.startSeconds, beats: beats,
            beatsPerQuarter: adopted.beatsPerQuarter)
    }

    private static func describe(_ failure: TabFile.Failure) -> String {
        switch failure {
        case .unsupported:
            "Only Guitar Pro 7 and 8 (.gp) and MusicXML files can be imported. Open an older Guitar Pro file (.gp5, .gpx) in MuseScore (free) and export it as MusicXML, then import that."
        case .unreadable: "That file is damaged, or isn't what its name says."
        case .noTab: "That score has no part written as tab."
        case .tooLarge: "That file holds far more than a song's tab."
        }
    }
}

/// A part chosen of a tab, by its position in the file, with the tab it
/// was chosen from: a tab adopted since shows its first.
private struct ChosenPart: Equatable {
    let tabID: UUID
    let part: Int
}
