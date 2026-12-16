import Foundation
import SwiftData

/// A person's ordered list of songs to play through, one after another.
@Model
public final class Setlist {
    /// The identity.
    public var id = UUID()
    /// Whose it is: a ``Person/id``.
    public var personID = UUID()
    /// What the person called it.
    public var name = ""
    /// The songs' paths in the library, in order, one a line; a song may
    /// come more than once.
    public var songPathsText = ""
    /// When it was made, for listing oldest first.
    public var createdAt = Date.now

    /// The songs' paths, in order.
    public var songPaths: [String] {
        get { songPathsText.split(separator: "\n").map(String.init) }
        set { songPathsText = newValue.joined(separator: "\n") }
    }

    /// An empty setlist called `name`, for `personID`.
    public init(personID: UUID, name: String, at date: Date) {
        self.personID = personID
        self.name = name
        createdAt = date
    }
}

/// Version 11 adds ``Setlist``.
public enum JournalSchemaV11: VersionedSchema {
    /// 11.0.0.
    public static let versionIdentifier = Schema.Version(11, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV10.models + [Setlist.self]
    }
}

extension Journal {
    /// `person`'s setlists, oldest first.
    public func setlists(for person: Person) throws -> [Setlist] {
        let id = person.id
        return try context.fetch(
            FetchDescriptor<Setlist>(
                predicate: #Predicate { $0.personID == id }, sortBy: [SortDescriptor(\.createdAt)]))
    }

    /// A new, empty setlist called `name` for `person`.
    @discardableResult
    public func addSetlist(
        named name: String, for person: Person, at date: Date
    ) throws -> Setlist {
        return try write {
            let setlist = Setlist(personID: person.id, name: name, at: date)
            context.insert(setlist)
            return setlist
        }
    }

    /// Sets `setlist`'s songs, in order.
    public func setSongs(_ paths: [String], of setlist: Setlist) throws {
        try write {
            setlist.songPaths = paths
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

    /// Removes `person`'s setlists, with the person.
    func removeSetlists(of person: Person) throws {
        let id = person.id
        try context.delete(model: Setlist.self, where: #Predicate { $0.personID == id })
    }
}
