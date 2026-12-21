import Foundation
import PracticeVocabulary
import SwiftData

/// A person's ordered list of songs to play through, one after another.
@Model
public final class Setlist {
    /// The identity.
    public internal(set) var id = UUID()
    /// Whose it is, one way.
    var person: Person
    /// What the person called it.
    public internal(set) var name = ""
    /// When it was made, for listing oldest first.
    public internal(set) var createdAt = Date.now
    /// Its songs, each at its place.
    @Relationship(deleteRule: .cascade, inverse: \SetlistEntry.setlist)
    var entries: [SetlistEntry]? = []

    /// An empty setlist called `name`, for `person`.
    init(person: Person, name: String, at date: Date) {
        self.person = person
        self.name = name
        createdAt = date
    }

    /// Its songs, in order; a song may come more than once.
    public var songIDs: [SongID] {
        (entries ?? []).sorted { $0.position < $1.position }.map(\.song.songID)
    }
}

/// A song at one place in a setlist.
@Model
final class SetlistEntry {
    /// The identity.
    var id = UUID()
    /// The setlist it is in.
    var setlist: Setlist
    /// Its place, from 0.
    var position = 0
    /// The song, one way.
    var song: SongRecord

    /// `song` at `position` of `setlist`.
    init(setlist: Setlist, position: Int, song: SongRecord) {
        self.setlist = setlist
        self.position = position
        self.song = song
    }
}

extension Journal {
    /// `person`'s setlists, oldest first.
    public func setlists(for person: Person) throws -> [Setlist] {
        let personID = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<Setlist>(
                predicate: #Predicate { $0.person.persistentModelID == personID },
                sortBy: [SortDescriptor(\.createdAt)]))
    }

    /// A new, empty setlist called `name` for `person`.
    @discardableResult
    public func addSetlist(
        named name: String, for person: Person, at date: Date
    ) throws -> Setlist {
        return try write {
            let setlist = Setlist(person: person, name: name, at: date)
            context.insert(setlist)
            return setlist
        }
    }

    /// Sets `setlist`'s songs, in order. A song it holds already stays,
    /// in the Trash too, as Put Back may bring it back; one added must be
    /// in the library: any other throws ``Failure/songUnknown``.
    public func setSongs(_ songs: [SongID], of setlist: Setlist) throws {
        try write {
            let old = setlist.entries ?? []
            let held = Dictionary(
                old.map { ($0.song.songID, $0.song) }, uniquingKeysWith: { first, _ in first })
            let entries = try songs.enumerated().map { position, song in
                SetlistEntry(
                    setlist: setlist, position: position, song: try held[song] ?? record(of: song))
            }
            for entry in entries { context.insert(entry) }
            // Through the setlist's own setter, so whoever reads its songs
            // hears the change, whatever SwiftData tells of the inverse:
            // on macOS 27.0.1 it told nothing, and the screen kept the
            // songs it had.
            setlist.entries = entries
            for entry in old { context.delete(entry) }
        }
    }

    /// Renames `setlist`.
    public func rename(_ setlist: Setlist, to name: String) throws {
        try write {
            setlist.name = name
        }
    }

    /// Deletes `setlist`; its songs stay in the library.
    public func remove(_ setlist: Setlist) throws {
        try write {
            context.delete(setlist)
        }
    }
}
