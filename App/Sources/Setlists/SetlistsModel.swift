import Foundation
import Journal
import Library
import Observation

/// The person's setlists: making, naming, filling and ordering them.
@MainActor
@Observable
final class SetlistsModel {
    private(set) var setlists: [Setlist] = []
    var selectedID: UUID?
    @ObservationIgnored private let journal: Journal?
    @ObservationIgnored private var person: Person?

    init(journal: Journal?) {
        self.journal = journal
    }

    var selected: Setlist? { setlists.first { $0.id == selectedID } ?? setlists.first }

    func refresh(for person: Person?) {
        self.person = person
        guard let journal, let person else {
            setlists = []
            return
        }
        setlists = (try? journal.setlists(for: person)) ?? []
        if selectedID == nil || !setlists.contains(where: { $0.id == selectedID }) {
            selectedID = setlists.first?.id
        }
    }

    /// A new setlist, chosen; `songs` in it if given.
    @discardableResult
    func add(named name: String, songs: [Song] = []) -> Setlist? {
        guard let journal, let person,
            let setlist = try? journal.addSetlist(
                named: name.isEmpty ? "New Setlist" : name, for: person, at: .now)
        else { return nil }
        try? journal.setSongs(songs.map(\.relativePath), of: setlist)
        refresh(for: person)
        selectedID = setlist.id
        return setlist
    }

    func rename(_ setlist: Setlist, to name: String) {
        guard !name.isEmpty else { return }
        try? journal?.rename(setlist, to: name)
        refresh(for: person)
    }

    func remove(_ setlist: Setlist) {
        try? journal?.remove(setlist)
        if selectedID == setlist.id { selectedID = nil }
        refresh(for: person)
    }

    /// Adds `songs` to the end of `setlist`.
    func append(_ songs: [Song], to setlist: Setlist) {
        try? journal?.setSongs(setlist.songPaths + songs.map(\.relativePath), of: setlist)
        refresh(for: person)
    }

    /// Moves the songs at `offsets` to before `destination`.
    func move(in setlist: Setlist, from offsets: IndexSet, to destination: Int) {
        var paths = setlist.songPaths
        paths.move(fromOffsets: offsets, toOffset: destination)
        try? journal?.setSongs(paths, of: setlist)
        refresh(for: person)
    }

    /// Moves the song at `index` one place up or down.
    func move(in setlist: Setlist, at index: Int, by step: Int) {
        let target = index + step
        guard setlist.songPaths.indices.contains(index), setlist.songPaths.indices.contains(target)
        else { return }
        var paths = setlist.songPaths
        paths.swapAt(index, target)
        try? journal?.setSongs(paths, of: setlist)
        refresh(for: person)
    }

    func removeSong(at index: Int, from setlist: Setlist) {
        var paths = setlist.songPaths
        guard paths.indices.contains(index) else { return }
        paths.remove(at: index)
        try? journal?.setSongs(paths, of: setlist)
        refresh(for: person)
    }
}
