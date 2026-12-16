import Foundation
import Library
import PracticeVocabulary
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
        /// When they were removed: only what they recorded until then is
        /// deleted, as someone restored on another Mac under the same ID
        /// may record into this library since.
        public let removedAt: Date

        /// `name`, whose ID was `id`, removed at `removedAt`.
        public init(id: UUID, name: String, removedAt: Date) {
            self.id = id
            self.name = name
            self.removedAt = removedAt
        }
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
    /// Someone on record already stays on it once, from the later removal,
    /// as one restored and removed again loses what they recorded since.
    /// A record that can't be read as one is set aside, never saved over,
    /// and begun anew, so it never stops a removal: returns the name it
    /// was kept as beside it, to say, nil when none was.
    public func add(_ person: Removed) throws -> String? {
        try Self.recordLock.withLock { _ in
            var removed: [Removed]
            var setAside: String?
            do {
                removed = try read()
            } catch SongFile.Failure.damaged(let name) {
                (removed, setAside) = ([], name)
            }
            if let earlier = removed.firstIndex(where: { $0.id == person.id }) {
                guard person.removedAt > removed[earlier].removedAt else { return setAside }
                removed[earlier] = person
            } else {
                removed.append(person)
            }
            try write(removed)
            return setAside
        }
    }

    /// The people on record whose takes to delete, in the order they were
    /// removed: all but those among `present`, the people now, as one may
    /// be back (restored from a backup, under the ID they had) or still
    /// here (their removal failed once they were on record). None while
    /// nobody is present: the people weren't read, and anyone on record
    /// could be among them. Throws ``SongFile/Failure``: `damaged` for a
    /// record set aside, said once, as the next look finds no one on it.
    public func toDelete(sparing present: Set<UUID>) throws(SongFile.Failure) -> [Removed] {
        guard !present.isEmpty else { return [] }
        return try Self.recordLock.withLock { _ throws(SongFile.Failure) in try read() }
            .filter { !present.contains($0.id) }
    }

    /// Deletes the takes `person` recorded until they were removed from
    /// every song in the library, once every take of theirs being saved
    /// is (`limit` at most): each song's as its list is then, so one they
    /// recorded since, restored elsewhere, is kept. A take of theirs saved
    /// after, or in a folder that couldn't be opened, is deleted as the
    /// library next opens; the library's list says the folder. Throws
    /// ``LibraryProblems/TakesNotDeleted``, to say: when the library's
    /// folder isn't there (gone, it is never taken for one with no songs)
    /// or can't be read, deleting nothing, and when a song's takes of
    /// theirs can't be deleted, naming the folder, the rest deleted all
    /// the same, the song named by its title in `titles`.
    @concurrent
    public func delete(
        _ person: Removed, titles: [SongID: String],
        waitingAtMost limit: DispatchTimeInterval = .seconds(10)
    ) async throws(LibraryProblems.TakesNotDeleted) {
        if let failure = await delete([person], titles: titles, waitingAtMost: limit)[person.id] {
            throw failure
        }
    }

    /// Deletes the takes of each of `people` as
    /// ``delete(_:titles:waitingAtMost:)`` does, from one read of the
    /// library's songs for them all, as the library opens with everyone on
    /// record. Returns what couldn't be deleted, each person's by their
    /// ID; none when everything went.
    @concurrent
    public func delete(
        _ people: [Removed], titles: [SongID: String],
        waitingAtMost limit: DispatchTimeInterval = .seconds(10)
    ) async -> [UUID: LibraryProblems.TakesNotDeleted] {
        for person in people {
            _ = await TakeSaves.stillSaving(recordedBy: person.id, after: limit)
        }
        let notReached = { (person: Removed) in
            LibraryProblems.TakesNotDeleted(of: person.name, .libraryNotReached)
        }
        guard let songs = songFoldersIfThere() else {
            return Dictionary(people.map { ($0.id, notReached($0)) }) { first, _ in first }
        }
        var failures: [UUID: LibraryProblems.TakesNotDeleted] = [:]
        for person in people {
            let left = deleteTakes(of: person, from: songs, titles: titles)
            guard !left.isEmpty else { continue }
            // A drive gone as they were deleted fails every song alike.
            failures[person.id] =
                isLibraryThere ? .init(of: person.name, .foldersLeft(left)) : notReached(person)
        }
        return failures
    }

    /// The library's songs' folders, nil when its folder isn't there
    /// (gone, it is never taken for one with no songs) or can't be read.
    private func songFoldersIfThere() -> [SongFolderFound]? {
        guard isLibraryThere else { return nil }
        do {
            return try LibraryScanner.scan(in: location).folders
        } catch {
            // Said as the library not reached.
            return nil
        }
    }

    /// Deletes what `person` recorded until they were removed from each of
    /// `songs`, returning the folders of theirs that couldn't be: named in
    /// the failure by the song's title in `titles`, to delete again, the
    /// rest gone all the same.
    private func deleteTakes(
        of person: Removed, from songs: [SongFolderFound], titles: [SongID: String]
    ) -> [LibraryProblems.TakesNotDeleted.Left] {
        songs.compactMap { song in
            do {
                try TakeFiles.deleteTakes(
                    recordedBy: person.id, until: person.removedAt, in: song.folder)
                return nil
            } catch {
                return .init(
                    song: titles[song.id] ?? Song.untitled,
                    folder: TakeFiles.folder(recordedBy: person.id, in: song.folder))
            }
        }
    }

    /// How many takes `person` keeps in the library's songs, to say how
    /// many go before they're removed; nil when the library couldn't be
    /// read.
    @concurrent
    public func count(recordedBy person: UUID) async -> Int? {
        // Gone, it is never taken for a library with none.
        guard isLibraryThere else { return nil }
        do {
            return try LibraryScanner.scan(in: location).folders.reduce(0) { count, song in
                count + TakeFiles.list(recordedBy: person, in: song.folder).count
            }
        } catch {
            // Said as takes uncounted, not as none.
            return nil
        }
    }

    /// Whether the library's folder is there: a drive disconnected takes it.
    private var isLibraryThere: Bool {
        FileManager.default.fileExists(atPath: location.folder.path(percentEncoded: false))
    }

    /// The file the record is kept in, in the library's own folder.
    public var recordFile: URL {
        location.folder.appending(path: ".practicekit/removed-people.json")
    }

    /// The people on record, none when nobody was removed.
    private func read() throws(SongFile.Failure) -> [Removed] {
        try SongFile.read([Removed].self, from: recordFile) ?? []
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
