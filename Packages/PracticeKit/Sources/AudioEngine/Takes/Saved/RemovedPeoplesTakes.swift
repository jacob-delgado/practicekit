import Foundation
import Library
import PracticeVocabulary

/// The takes of the people removed from a library, deleted from every
/// song with them. The journal keeps who was removed, and when, for good
/// (`Journal.removedPeople()`), as a take of theirs can turn up after: in
/// a song dragged back from the Trash, a folder that couldn't be opened
/// then, or a take still being saved as they went. Each is deleted as the
/// library next opens. A record, not a look for every take of someone not
/// among the people: a journal made anew has none of them, and every take
/// would go.
public struct RemovedPeoplesTakes: Sendable {
    private let location: LibraryLocation

    /// The removed people's takes of the library at `location`.
    public init(in location: LibraryLocation) {
        self.location = location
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
        _ person: RemovedPersonFacts, titles: [SongID: String],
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
        _ people: [RemovedPersonFacts], titles: [SongID: String],
        waitingAtMost limit: DispatchTimeInterval = .seconds(10)
    ) async -> [UUID: LibraryProblems.TakesNotDeleted] {
        for person in people {
            _ = await TakeSaves.stillSaving(recordedBy: person.id, after: limit)
        }
        let notReached = { (person: RemovedPersonFacts) in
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
        of person: RemovedPersonFacts, from songs: [SongFolderFound], titles: [SongID: String]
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
}
