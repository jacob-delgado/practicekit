import Foundation
import Library
import Synchronization

/// The takes of the people removed from a library, deleted from every
/// song with them, and those people, on record in the library for good
/// (`.practicekit/removed-people.json`). Kept on record once their takes
/// are deleted, as a take of theirs can turn up after: in a song dragged
/// back from the Trash, a folder that couldn't be opened then, or a take
/// still being saved as they went. Each is deleted as the library next
/// opens. A record, not a look for every take of someone not among the
/// people: a journal made anew, or not read, has none of them, and every
/// take would go.
public struct RemovedPeoplesTakes: Sendable {
    /// A person removed.
    public struct Removed: Codable, Equatable, Sendable {
        /// Their ID, which the folders of their takes are named for.
        public let id: UUID
        /// Their name, to say whose takes couldn't be deleted.
        public let name: String

        /// `name`, whose ID was `id`.
        public init(id: UUID, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// Why a removed person's takes weren't all deleted, to delete again.
    /// A song's takes of theirs that couldn't be deleted throw
    /// ``LibraryProblems/FoldersNotOpened`` instead, naming the song.
    public enum DeleteFailure: Error, Equatable {
        /// The library's folder isn't there: its drive was disconnected,
        /// most likely. Nothing was deleted, as no song could be seen.
        case libraryGone
    }

    private let location: LibraryLocation
    /// Held while the record is read, changed and written, so two
    /// removals never write over each other's change.
    private static let recordLock = Mutex(())

    /// The removed people's takes of the library at `location`.
    public init(in location: LibraryLocation) {
        self.location = location
    }

    /// Puts `person`, to be removed, on record: before they are removed,
    /// so no removal ever leaves takes of theirs that no record names.
    /// Someone on record already stays on it once.
    public func add(_ person: Removed) throws {
        try Self.recordLock.withLock { _ in
            var removed = try read()
            guard !removed.contains(where: { $0.id == person.id }) else { return }
            removed.append(person)
            try write(removed)
        }
    }

    /// The people on record whose takes to delete, in the order they were
    /// removed: all but those among `present`, the people now, as one may
    /// be back (restored from a backup, under the ID they had) or still
    /// here (their removal failed once they were on record). None while
    /// nobody is present: the people weren't read, and anyone on record
    /// could be among them.
    public func toDelete(sparing present: Set<UUID>) throws -> [Removed] {
        guard !present.isEmpty else { return [] }
        return try Self.recordLock.withLock { _ in try read() }
            .filter { !present.contains($0.id) }
    }

    /// Deletes `person`'s takes from every song in the library, once every
    /// take of theirs being saved is (`limit` at most). A take of theirs
    /// saved after, or in a folder that couldn't be opened, is deleted as
    /// the library next opens; the library's list says the folder. Throws
    /// when the library's folder isn't there, deleting nothing, or can't
    /// be read, and when a song's takes of theirs can't be deleted, the
    /// rest deleted all the same.
    @concurrent
    public func delete(
        _ person: Removed, waitingAtMost limit: DispatchTimeInterval = .seconds(10)
    ) async throws {
        _ = await TakeSaves.stillSaving(recordedBy: person.id, after: limit)
        guard FileManager.default.fileExists(atPath: location.folder.path(percentEncoded: false))
        else { throw DeleteFailure.libraryGone }
        var notDeleted: [String] = []
        for song in try LibraryScanner.scan(in: location).songs {
            do {
                try TakeFiles.deleteAll(recordedBy: person.id, in: song.folder)
            } catch {
                // Named in the failure, to delete again; the rest go on.
                notDeleted.append(song.relativePath)
            }
        }
        guard notDeleted.isEmpty else {
            throw LibraryProblems.FoldersNotOpened(notDeleted, in: location.folder)
        }
    }

    /// The record, in the library's own folder.
    private var recordFile: URL {
        location.folder.appending(path: ".practicekit/removed-people.json")
    }

    private func read() throws -> [Removed] {
        let data: Data
        do {
            data = try Data(contentsOf: recordFile)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // Nobody was removed.
            return []
        }
        return try JSONDecoder().decode([Removed].self, from: data)
    }

    private func write(_ removed: [Removed]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            // Never the library's own folder: one gone isn't made again.
            try FileManager.default.createDirectory(
                at: recordFile.deletingLastPathComponent(), withIntermediateDirectories: false)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            // There already, with the journal.
        }
        try encoder.encode(removed).write(to: recordFile, options: .atomic)
    }
}
