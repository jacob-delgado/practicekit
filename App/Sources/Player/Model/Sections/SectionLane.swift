import Analysis
import Audio
import AudioEngine
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary

/// The song's named parts, as the player shows and edits them: suggested
/// as it first opens, changed in place, and kept in the journal for
/// everyone; and the rig each one plays for the person practicing, kept
/// in their setup of the song. Only this lane changes them, and not until
/// they are read, as keeping the few shown would remove the rest.
@MainActor
@Observable
final class SectionLane {
    /// The song's identity, which the journal keeps its sections by.
    private let song: SongID
    /// The song's name, as a read or save that failed is said.
    private let name: String
    /// The sections as the journal keeps them, once read.
    private(set) var kept = JournalRead<SongSections>.unread {
        didSet {
            shown.keep(kept.value ?? SongSections())
            place.follow(sections, rigs: rigs)
        }
    }
    /// The sections as shown: the suggestions on the click's bars as they
    /// are now, worked out from their edges as kept.
    private var shown = ShownSections()
    /// Which rig each section plays for the person, and how their rig
    /// changes, once read.
    private var keptRigs = JournalRead<SectionRigs>.unread {
        didSet { place.follow(sections, rigs: rigs) }
    }
    /// Where the song is playing, which follows the sections and their
    /// rigs as they are read or changed.
    @ObservationIgnored private let place: SongPlace
    @ObservationIgnored private let journal: Journal
    @ObservationIgnored private let problems: LibraryProblems
    /// The person practicing, whose rigs these are; nil while nobody is,
    /// when a rig chosen plays for this visit only.
    @ObservationIgnored private let person: Person?
    /// Where the person's reads and saves that fail are said.
    @ObservationIgnored private let practicing: LibraryProblems.Owner?

    /// The sections of `song` the journal keeps, saying in `problems` what
    /// fails, and the rigs `person` chose for them, their failures said as
    /// `practicing`'s; `place` follows them.
    init(
        song: Song, journal: Journal, problems: LibraryProblems, person: Person?,
        practicing: LibraryProblems.Owner?, place: SongPlace
    ) {
        self.song = song.id
        self.place = place
        name = song.name
        self.journal = journal
        self.problems = problems
        self.person = person
        self.practicing = practicing
    }

    /// The song's named parts, as shown; none while they weren't read.
    ///
    /// SongPlace follows this from `kept`'s didSet and
    /// ``show(onBars:songSeconds:)``: a new input needs one too.
    var sections: SongSections { shown.shown }

    /// Which rig each section plays, and how the rig changes: none, by
    /// section, while they weren't read.
    ///
    /// SongPlace follows this from `keptRigs`' didSet: a new input needs
    /// one too.
    var rigs: SectionRigs { keptRigs.value ?? SectionRigs() }

    /// Reads the sections the journal keeps; whether it could.
    @discardableResult
    func read() -> Bool {
        let (journal, song) = (journal, song)
        return problems.attempt(.notRead("\(name)'s sections")) { [weak self] in
            self?.kept = .read(try journal.sections(of: song))
        }
    }

    /// Reads the rigs the person chose; whether it could. None while
    /// nobody practices.
    @discardableResult
    func readRigs() -> Bool {
        guard let person else {
            keptRigs = .read(SectionRigs())
            return true
        }
        let (journal, song, owned) = (journal, song, problems.owned(by: practicing))
        return owned.attempt(.notRead("\(name)'s section rigs")) { [weak self] in
            self?.keptRigs = .read(try journal.sectionRigs(of: song, for: person))
        }
    }

    /// Makes `change` to the sections as shown, and keeps what it changed
    /// in the journal for everyone (``ShownSections/change(_:)``); not
    /// until they are read, as keeping the rest would remove them. A
    /// section added that is the same part as one removed, within
    /// `leeway` seconds of each edge, a bar, is that one again
    /// (``Journal/setSections(_:of:leeway:at:)``). Every window's Today
    /// follows.
    func change(leeway: Double, _ change: (inout SongSections) -> Void) {
        if !kept.isRead { read() }
        // Unread: the read that failed is said in the window's notice,
        // with Try Again, and nothing is kept over the journal's.
        guard kept.isRead else { return }
        var changed = shown
        changed.change(change)
        let sections = changed.kept
        kept = .read(sections)
        keep { journal, song in try journal.setSections(sections, of: song, leeway: leeway) }
    }

    /// Shows the suggestions on `barStarts`, the click's bars as they are
    /// now, in a song `songSeconds` long, as the person moves its accent
    /// or changes its beats: nothing is kept, so a bar changed and changed
    /// back shows each where it was.
    func show(onBars barStarts: [Double], songSeconds: Double) {
        var moved = shown
        moved.show(onBars: barStarts, songSeconds: songSeconds)
        guard moved != shown else { return }
        shown = moved
        place.follow(sections, rigs: rigs)
    }

    /// Keeps a change of the sections with `write`, then reads them and
    /// the person's rigs as kept, as a section added may have taken the
    /// identity, and the rig, of one removed; and has every window read
    /// the library again: a Today planning a part removed or renamed here
    /// plans what the song has now.
    private func keep(_ write: @escaping @MainActor (Journal, SongID) throws -> Void) {
        let (journal, song) = (journal, song)
        problems.attempt(.notSaved("\(name)'s sections")) { [weak self] in
            try write(journal, song)
            self?.read()
            self?.readRigs()
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
        }
    }

    /// Plays `section` with the rig in `slot`, or with whatever rig is on
    /// when nil, and keeps it as the person's; not while their rigs
    /// couldn't be read, as keeping one would show the rest as none.
    func setRig(_ slot: RigSlot?, of section: SectionID) {
        guard change({ $0.setSlot(slot, of: section) }), let person else { return }
        let (journal, song) = (journal, song)
        problems.owned(by: practicing).attempt(.notSaved("\(name)'s section rigs")) {
            try journal.setRig(slot, of: section, ofSong: song, for: person)
        }
    }

    /// Changes the rig by section or with the person's pedal, and keeps it
    /// as theirs; not while their rigs couldn't be read.
    func setRigSwitching(_ switching: SectionRigs.RigSwitching) {
        guard change({ $0.rigSwitching = switching }), let person else { return }
        let (journal, song) = (journal, song)
        problems.owned(by: practicing).attempt(.notSaved("\(name)'s rig changes")) {
            try journal.setRigSwitching(switching, of: song, for: person)
        }
    }

    /// Changes the rigs shown with `change`, reading them first if they
    /// weren't; whether it could.
    private func change(_ change: (inout SectionRigs) -> Void) -> Bool {
        if !keptRigs.isRead { readRigs() }
        do {
            _ = try keptRigs.change(change)
            return true
        } catch {
            // Unread: the read that failed is said in the window's notice,
            // with Try Again, and nothing is kept over the journal's.
            return false
        }
    }

    /// The sections found in `stems`, unconfirmed ("Chorus?", dashed
    /// until the person confirms or edits them), for a song whose sections
    /// were never found: found once, as it first opens, so a person who
    /// removed every one keeps none. Nil for a song whose were.
    func find(in stems: [Stem: AudioSamples]) async -> [SongSection]? {
        guard kept.isRead, !wereFound() else { return nil }
        let suggestions = await Task.detached(priority: .utility) {
            SectionFinder.suggest(
                harmony: [stems[.bass], stems[.other]].compactMap { $0 },
                layers: Stem.allCases.compactMap { stems[$0] })
        }.value
        return suggestions.map {
            SongSection(name: $0.name, start: $0.start, end: $0.end, isConfirmed: false)
        }
    }

    /// Keeps `found` as the song's suggested sections, `songSeconds` long,
    /// each edge, found on a whole second, moved onto the nearest of
    /// `barStarts`, the bars the click counts
    /// (``SongSections/snapSuggestions(to:songSeconds:edgesLateBy:)``):
    /// kept so, and shown on the click's bars as they change.
    /// One the person has, or had and removed, keeps its identity and
    /// their name, within a bar either way, as long as `bars` says a bar
    /// lasts there (``Journal/keepFoundSections(_:of:barSeconds:at:)``).
    func keep(
        found: [SongSection], onBars barStarts: [Double], songSeconds: Double, bars: BarLengths
    ) {
        var snapped = SongSections(found)
        snapped.snapSuggestions(
            to: barStarts, songSeconds: songSeconds, edgesLateBy: SectionFinder.edgeLateSeconds)
        keep { journal, song in
            try journal.keepFoundSections(snapped.all, of: song, barSeconds: bars.seconds(over:))
        }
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

extension SectionLane {
    /// Shows `rigs` as the person's, never saved: for previews.
    func previewing(_ rigs: SectionRigs) {
        keptRigs = .read(rigs)
    }
}
