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
    @ObservationIgnored private let problems: JournalProblems
    @ObservationIgnored private var person: Person?

    init(journal: Journal?, problems: JournalProblems) {
        self.journal = journal
        self.problems = problems
    }

    var selected: Setlist? { setlists.first { $0.id == selectedID } ?? setlists.first }

    func refresh(for person: Person?) {
        self.person = person
        guard let journal, let person else {
            setlists = []
            return
        }
        problems.attempt(.notRead("your setlists")) { [self] in
            setlists = try journal.setlists(for: person)
            if selectedID == nil || !setlists.contains(where: { $0.id == selectedID }) {
                selectedID = setlists.first?.id
            }
        }
    }

    /// A new setlist, chosen; `songs` in it if given.
    func add(named name: String, songs: [Song] = []) {
        guard let journal, let person else { return }
        let title = name.isEmpty ? "New Setlist" : name
        let paths = songs.map(\.relativePath)
        let date = Date.now
        problems.attempt(.notSaved("your new setlist")) { [self] in
            let setlist = try journal.addSetlist(named: title, for: person, at: date)
            selectedID = setlist.id
            if paths.isEmpty { refresh(for: person) } else { save(paths, of: setlist) }
        }
    }

    func rename(_ setlist: Setlist, to name: String) {
        guard let journal, !name.isEmpty else { return }
        problems.attempt(.notSaved("the setlist's new name", of: setlist.id)) { [self] in
            try journal.rename(setlist, to: name)
            refresh(for: person)
        }
    }

    func remove(_ setlist: Setlist) {
        guard let journal else { return }
        problems.attempt(.couldNot("remove the setlist")) { [self] in
            try journal.remove(setlist)
            if selectedID == setlist.id { selectedID = nil }
            refresh(for: person)
        }
    }

    /// Adds `songs` to the end of `setlist`.
    func append(_ songs: [Song], to setlist: Setlist) {
        save(setlist.songPaths + songs.map(\.relativePath), of: setlist)
    }

    /// Moves the songs at `offsets` to before `destination`.
    func move(in setlist: Setlist, from offsets: IndexSet, to destination: Int) {
        var paths = setlist.songPaths
        paths.move(fromOffsets: offsets, toOffset: destination)
        save(paths, of: setlist)
    }

    /// Moves the song at `index` one place up or down.
    func move(in setlist: Setlist, at index: Int, by step: Int) {
        let target = index + step
        guard setlist.songPaths.indices.contains(index), setlist.songPaths.indices.contains(target)
        else { return }
        var paths = setlist.songPaths
        paths.swapAt(index, target)
        save(paths, of: setlist)
    }

    func removeSong(at index: Int, from setlist: Setlist) {
        var paths = setlist.songPaths
        guard paths.indices.contains(index) else { return }
        paths.remove(at: index)
        save(paths, of: setlist)
    }

    /// Saves `paths` as `setlist`'s songs, in order, and reads the setlists
    /// again.
    private func save(_ paths: [String], of setlist: Setlist) {
        guard let journal else { return }
        problems.attempt(.notSaved("the songs in your setlist", of: setlist.id)) { [self] in
            try journal.setSongs(paths, of: setlist)
            refresh(for: person)
        }
    }
}
