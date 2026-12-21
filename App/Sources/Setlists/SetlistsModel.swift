import AudioEngine
import Foundation
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary
import Theory

/// The person's setlists: making, naming, filling and ordering them.
@MainActor
@Observable
final class SetlistsModel {
    /// How a song was last set up in the player, its likely key (nil for
    /// the journal's), and how it was recorded: its tuning and the band's
    /// capo.
    struct Setup: Sendable {
        var settings = SongSettings()
        var key: ModalScale?
        var tuning = SongTuning()
    }

    /// A song's row: its key and tempo, and how the guitar is set up to
    /// play it, to say what changes from the song before.
    struct Row: Equatable {
        /// "Key: A (up 2 frets) · about 78 BPM (85%)"; nil when neither is
        /// known.
        let line: String?
        let guitar: GuitarSetup
    }

    private(set) var setlists: [ListedSetlist] = []
    var selectedID: UUID?
    /// Whether File › New Setlist… asked for a setlist to name, which the
    /// Setlists screen asks for as it shows.
    var isAskingForNewSetlist = false
    /// Each song's row.
    private(set) var rows: [SongID: Row] = [:]
    /// How many times the setups were asked for again, by Try Again after
    /// the songs' keys couldn't be read: the page reads them on each.
    private(set) var setupsAskedFor = 0
    @ObservationIgnored private let journal: Journal
    @ObservationIgnored private let problems: PersonProblems
    @ObservationIgnored private let readSetup: @Sendable (Song) -> Setup?
    /// Whose it is, for good: nil while nobody practices.
    let person: Person?

    /// `person`'s setlists kept in `journal`; `readSetup` gives a song's saved setup,
    /// from beside the song unless a preview hands over its own.
    init(
        for person: Person?, journal: Journal, problems: PersonProblems,
        readSetup: @escaping @Sendable (Song) -> Setup? = SetlistsModel.savedSetup
    ) {
        self.person = person
        self.journal = journal
        self.problems = problems
        self.readSetup = readSetup
    }

    /// Those of `songs` a setlist holds: the ones whose setup a row shows.
    func listed(in songs: [Song]) -> [Song] {
        let listed = Set(setlists.flatMap(\.songIDs))
        return songs.filter { listed.contains($0.id) }
    }

    /// Reads how each of `songs` was last set up in the player, away from
    /// the main actor: each song's setup is a few files beside it. A song
    /// whose setup says no key has its likely key from the journal.
    func readSetups(of songs: [Song]) async {
        let readSetup = readSetup
        let keys = await likelyKeys(of: songs)
        let read = await Task.detached(priority: .userInitiated) {
            songs.compactMap { song in
                readSetup(song).map { setup in
                    var setup = setup
                    setup.key = setup.key ?? keys[song.id]
                    return (song.id, Self.row(of: song, setup: setup))
                }
            }
        }.value
        // A newer read, for other songs, has taken over.
        guard !Task.isCancelled else { return }
        rows = Dictionary(read, uniquingKeysWith: { first, _ in first })
    }

    /// The setup of `song`: its settings saved beside it, as recorded
    /// where none were or they can't be read, which is only shown, so a
    /// damaged file is left for the player to set aside; and how it was
    /// recorded. Its likely key is the journal's (``readSetups(of:)``).
    nonisolated static func savedSetup(_ song: Song) -> Setup? {
        let folder = song.folder
        return Setup(
            settings: SongFile.peek(SongSettings.self, from: SongSettings.url(in: folder))
                ?? SongSettings(),
            tuning: song.facts.tuning)
    }

    /// Each of `songs`' likely key
    /// (``Journal/likelyKeys(of:problems:readAgain:)``). Try Again after a
    /// read that failed asks for the setups again (``setupsAskedFor``).
    private func likelyKeys(of songs: [Song]) async -> [SongID: ModalScale] {
        await journal.likelyKeys(of: songs, problems: problems) { [weak self] in
            self?.setupsAskedFor += 1
        }
    }

    /// "Key: A (up 2 frets) · about 78 BPM (85%)", in the words of the
    /// player's controls: the key heard and the tempo at the saved speed,
    /// each left out when unknown; and the tuning and capo the guitar needs
    /// to play the band's shapes.
    private nonisolated static func row(of song: Song, setup: Setup) -> Row {
        let settings = setup.settings
        let percent = Int((settings.speed * 100).rounded())
        var parts: [String] = []
        if let named = HeardKey(recorded: setup.key, shift: settings.keyShift).named {
            parts.append("Key: \(named)")
        }
        // As the player says it: the whole tempo at the speed, "about"
        // while it's estimated.
        if let bpm = song.tempo.fullSpeedBPM {
            let about = song.tempo.isConfirmed ? "" : "about "
            let tempo = "\(about)\(Int((Double(bpm) * settings.speed).rounded())) BPM"
            parts.append(settings.speed == 1 ? tempo : "\(tempo) (\(percent)%)")
        } else if settings.speed != 1 {
            parts.append("Speed: \(percent)%")
        }
        return Row(
            line: parts.isEmpty ? nil : parts.joined(separator: " · "),
            guitar: setup.tuning.guitar(playing: settings.keyShift))
    }

    /// What the guitar needs changed before each of `songs`, in order,
    /// from the song before (standard, no capo, before the first): "Retune
    /// to Drop D, capo on 1"; nil where nothing changes, or a song's setup
    /// isn't known, which a run passes over.
    func guitarChanges(along songs: [SongID]) -> [String?] {
        SetlistPlaythrough.changes(along: guitars(along: songs))
    }

    /// The guitar each song asks for, nil where it isn't known.
    func guitars(along songs: [SongID]) -> [GuitarSetup?] {
        songs.map { rows[$0]?.guitar }
    }

    var selected: ListedSetlist? { setlists.first { $0.id == selectedID } ?? setlists.first }

    func refresh() {
        guard let person else {
            setlists = []
            return
        }
        problems.attempt(.notRead("your setlists")) { [self] in
            setlists = try journal.setlists(for: person).map(ListedSetlist.init)
            if selectedID == nil || !setlists.contains(where: { $0.id == selectedID }) {
                selectedID = setlists.first?.id
            }
        }
    }

    /// A new setlist, chosen; `songs` in it if given.
    func add(named name: String, songs: [Song] = []) {
        guard let person else { return }
        let title = name.isEmpty ? "New Setlist" : name
        let songIDs = songs.map(\.id)
        let date = Date.now
        problems.attempt(.notSaved("your new setlist")) { [self] in
            let setlist = try journal.addSetlist(named: title, for: person, at: date)
            selectedID = setlist.id
            if songIDs.isEmpty { refresh() } else { save(songIDs, of: setlist) }
        }
    }

    func rename(_ setlist: ListedSetlist, to name: String) {
        guard !name.isEmpty else { return }
        problems.attempt(.notSaved("the setlist's new name", of: setlist.id)) { [self] in
            try journal.rename(setlist.setlist, to: name)
            refresh()
        }
    }

    func remove(_ setlist: ListedSetlist) {
        problems.attempt(.couldNot("remove the setlist")) { [self] in
            try journal.remove(setlist.setlist)
            if selectedID == setlist.id { selectedID = nil }
            refresh()
        }
    }

    /// Adds `songs` to the end of `setlist`.
    func append(_ songs: [Song], to setlist: ListedSetlist) {
        save(setlist.songIDs + songs.map(\.id), of: setlist.setlist)
    }

    /// Moves the songs at `offsets` to before `destination`.
    func move(in setlist: ListedSetlist, from offsets: IndexSet, to destination: Int) {
        var songIDs = setlist.songIDs
        songIDs.move(fromOffsets: offsets, toOffset: destination)
        save(songIDs, of: setlist.setlist)
    }

    /// Moves the song at `index` one place up or down.
    func move(in setlist: ListedSetlist, at index: Int, by step: Int) {
        let target = index + step
        guard setlist.songIDs.indices.contains(index), setlist.songIDs.indices.contains(target)
        else { return }
        var songIDs = setlist.songIDs
        songIDs.swapAt(index, target)
        save(songIDs, of: setlist.setlist)
    }

    func removeSong(at index: Int, from setlist: ListedSetlist) {
        var songIDs = setlist.songIDs
        guard songIDs.indices.contains(index) else { return }
        songIDs.remove(at: index)
        save(songIDs, of: setlist.setlist)
    }

    /// Saves `songs` as `setlist`'s songs, in order, and reads the setlists
    /// again.
    private func save(_ songs: [SongID], of setlist: Setlist) {
        problems.attempt(.notSaved("the songs in your setlist", of: setlist.id)) { [self] in
            try journal.setSongs(songs, of: setlist)
            refresh()
        }
    }
}

/// A setlist as the screen shows it, its songs read as values at each
/// refresh: a change to them is a change the screen sees, whatever
/// SwiftData tells of the setlist's own entries. The setlist is kept for
/// the writes.
struct ListedSetlist: Identifiable, Equatable {
    let id: UUID
    let name: String
    /// Its songs, in order; a song may come more than once.
    let songIDs: [SongID]
    let setlist: Setlist

    init(_ setlist: Setlist) {
        id = setlist.id
        name = setlist.name
        songIDs = setlist.songIDs
        self.setlist = setlist
    }
}
