import Foundation
import PracticeVocabulary

/// A take recorded, its sound saved, for its row: ids and values, never
/// models, so it outlives the journal it was recorded under.
public struct SavedTake: Equatable, Sendable {
    /// Who recorded it, by their identity.
    public let person: UUID
    /// The song it was recorded over.
    public let song: SongID
    /// The song's title as it was recorded, for Quit to name while the
    /// row waits, as the journal that knows the song is closed.
    public let songName: String
    /// What its row keeps.
    public let facts: TakeFacts
    /// Its sound, by its full path: the library open may change while the
    /// row waits.
    public let sound: URL

    /// The take `facts` that `person` recorded over `song`, titled
    /// `songName`, its sound at `sound`.
    public init(person: UUID, song: SongID, songName: String, facts: TakeFacts, sound: URL) {
        self.person = person
        self.song = song
        self.songName = songName
        self.facts = facts
        self.sound = sound
    }
}

/// Each take's row, written as its sound is saved, through one journal
/// after another. A row the journal can't take now, closed or closing as
/// it fails to save, waits here, outside any journal, and is written once
/// another opens. One whose song went to the Trash as it was saved waits
/// for the song, and is written once the song is back while the app runs
/// (``Journal/onSongsBack``). One for someone removed is refused, and its
/// sound deleted, as their recordings are.
@MainActor
public final class TakeRows {
    /// How a take's row went.
    public enum Outcome: Equatable, Sendable {
        /// Kept in the journal.
        case kept
        /// Waiting for a journal to open.
        case waiting
        /// Refused for now, as its song isn't in the library: gone to the
        /// Trash as it was saved. Its sound went with it; the row is
        /// written once the song is back, put back or found again, while
        /// the app runs.
        case songGone
        /// Refused, as its recorder was removed: its sound is deleted too.
        case recorderRemoved
        /// Refused, as a journal that doesn't know its recorder refuses
        /// it, opened by Start Over as its sound was saved. Its sound
        /// stays, said as `unlisted`.
        case notKept(Unlisted)
        /// Refused for what the app rules out: the row found invalid as it
        /// was saved, or its take's ID in use. Its sound stays, unlisted,
        /// and the caller reports it as a mistake, never the person's.
        case refused(Journal.Failure)
    }

    /// The rows waiting for a journal to open, oldest first.
    public private(set) var waiting: [SavedTake] = []
    /// The rows waiting for their songs to come back from the Trash,
    /// oldest first: kept only while the app runs, as their sounds wait
    /// in the Trash too, so Quit asks about them, as a song put back
    /// first lists them.
    public private(set) var waitingForSongs: [SavedTake] = []
    private var journal: Journal?
    private let deleteSound: (URL) throws -> Void
    private let soundExists: (URL) -> Bool
    private let reportRefusal: (Journal.Failure) -> Void

    /// Rows written through each journal opened, a take's sound deleted
    /// by `deleteSound` and looked for by `soundExists`; a row the journal
    /// refuses for what the app rules out, as it is written later than it
    /// was saved, handed to `reportRefusal`, to report as a mistake.
    public init(
        deleteSound: @escaping (URL) throws -> Void, soundExists: @escaping (URL) -> Bool,
        reportingRefusal reportRefusal: @escaping (Journal.Failure) -> Void
    ) {
        self.deleteSound = deleteSound
        self.soundExists = soundExists
        self.reportRefusal = reportRefusal
    }

    /// `journal` opened: rows are written through it from now on. Those
    /// waiting are written by ``writeWaiting()``; those waiting for their
    /// songs as it lists them again.
    public func opened(_ journal: Journal) {
        self.journal = journal
        journal.onSongsBack = { [weak self] songs in self?.songsBack(songs) }
    }

    /// Keeps `take`'s row in the journal open, or, while none can take
    /// it, keeps it waiting.
    public func save(_ take: SavedTake) -> Outcome {
        guard let journal else {
            waiting.append(take)
            return .waiting
        }
        do {
            let outcome = try write(take, in: journal)
            if outcome == .songGone { waitingForSongs.append(take) }
            return outcome
        } catch {
            // The journal closed, or couldn't be read: the next takes it.
            waiting.append(take)
            return .waiting
        }
    }

    /// The rows waiting for songs the Trash still holds, oldest first:
    /// those Put Back can still list, which Quit asks about. A song whose
    /// folder the Trash no longer holds, emptied in Finder, is gone for
    /// good, its take's sound with it, and nothing could list its take
    /// again. Looks in the Trash away from the main actor; throws
    /// `CancellationError` once its task is given up.
    public func waitingForSongsStillInTheTrash() async throws -> [SavedTake] {
        guard let journal, !waitingForSongs.isEmpty else { return waitingForSongs }
        let inTrash = try journal.inTrash(Set(waitingForSongs.map(\.song)))
        let held = Set(try await TrashedSong.stillHeld(inTrash).map(\.id))
        return waitingForSongs.filter { held.contains($0.song) }
    }

    /// Writes the rows waiting for `songs`, listed again, through the
    /// journal open. One it can't take now waits for the next journal; one
    /// it refuses now (its recorder removed meanwhile, or unknown to a
    /// journal Start Over made) is let go, its sound kept, as no window
    /// waits to be told; one refused for what the app rules out is
    /// reported.
    private func songsBack(_ songs: Set<SongID>) {
        guard let journal else { return }
        let back = waitingForSongs.filter { songs.contains($0.song) }
        waitingForSongs.removeAll { songs.contains($0.song) }
        for take in back {
            do {
                switch try write(take, in: journal) {
                case .songGone: waitingForSongs.append(take)
                case .refused(let failure): reportRefusal(failure)
                case .kept, .waiting, .recorderRemoved, .notKept: break
                }
            } catch {
                // The journal closed meanwhile: the next takes it.
                waiting.append(take)
            }
        }
    }

    /// Takes whose rows were let go as the journal opened doesn't know
    /// their songs or who recorded them, their sounds kept: a new
    /// journal's, after Start Over.
    public struct Unlisted: Equatable, Sendable {
        /// Their sounds, oldest first.
        public let sounds: [URL]

        /// What happened to them, to say, with what Show in Finder is
        /// for: a practice history opened by Start Over knows neither
        /// their songs nor who recorded them.
        public var sentence: String {
            let before = "before starting over won't be listed."
            guard sounds.count > 1 else {
                return "A take you recorded \(before) Its recording is still in its song's "
                    + "folder: click Show in Finder to see it, then press Space to listen."
            }
            let count = sounds.count.spelledOut
            return "\(count.prefix(1).uppercased() + count.dropFirst()) takes you recorded "
                + "\(before) Their recordings are still in their songs' folders: click Show in "
                + "Finder to see them, then press Space to listen to one."
        }
    }

    /// Writes the rows waiting, each in a write of its own, through the
    /// journal open: one whose sound isn't found too, on a drive not
    /// connected or in a folder in the Trash, so it's listed as missing
    /// and shows again once its sound is back; one whose song is in the
    /// Trash waits for it to come back; one the journal refuses is let
    /// go, and one it refuses for what the app rules out reported, as
    /// the rows were made to report it
    /// (``init(deleteSound:soundExists:reportingRefusal:)``). They stop at
    /// the first the journal can't take now, which waits on with those
    /// after it. Returns those let go whose sounds are there, unlisted, to
    /// say so; nil with none.
    @discardableResult
    public func writeWaiting() -> Unlisted? {
        guard let journal else { return nil }
        var unlisted: [URL] = []
        writing: while let take = waiting.first {
            do {
                switch try write(take, in: journal) {
                case .notKept:
                    if soundExists(take.sound) { unlisted.append(take.sound) }
                case .songGone: waitingForSongs.append(take)
                case .refused(let failure): reportRefusal(failure)
                case .kept, .waiting, .recorderRemoved: break
                }
            } catch {
                // Closed again: it waits for the next journal.
                break writing
            }
            waiting.removeFirst()
        }
        return unlisted.isEmpty ? nil : Unlisted(sounds: unlisted)
    }

    /// Writes `take`'s row through `journal`, saying how it went; throws
    /// where the journal can't take it now, closed or failing to save.
    private func write(_ take: SavedTake, in journal: Journal) throws -> Outcome {
        guard let recorder = try journal.people().first(where: { $0.id == take.person }) else {
            let isRemoved = try journal.removedPeople().contains { $0.id == take.person }
            return isRemoved ? deleteSound(of: take) : .notKept(Unlisted(sounds: [take.sound]))
        }
        do {
            try journal.addTake(take.facts, of: take.song, recordedBy: recorder)
            return .kept
        } catch Journal.Failure.personBeingRemoved {
            return deleteSound(of: take)
        } catch Journal.Failure.songUnknown {
            return .songGone
        } catch Journal.Failure.notSaved {
            return .refused(.notSaved)
        } catch Journal.Failure.takeIdentityInUse {
            return .refused(.takeIdentityInUse)
        }
    }

    /// Deletes the sound of `take`, whose recorder was removed.
    private func deleteSound(of take: SavedTake) -> Outcome {
        do {
            try deleteSound(take.sound)
        } catch {
            // Dated as it stopped, before the removal, it goes with the
            // rest of theirs as the library next opens.
        }
        return .recorderRemoved
    }
}
