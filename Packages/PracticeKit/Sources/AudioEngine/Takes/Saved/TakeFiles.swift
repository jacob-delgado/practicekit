import Audio
import Foundation
import Library
import PracticeVocabulary

/// A song's takes' sounds, kept beside it, each person's apart in a folder
/// of their own in the song's `takes` folder, named for their ID: each
/// take's sound as 24-bit FLAC, named for the take. The journal keeps each
/// take's row (``TakeFacts``): where it belongs, the speed it was recorded
/// at, when, and whether it is heard. A take is only ever its own
/// person's: none is listed, played, changed or shared for anyone else.
public enum TakeFiles {
    /// A take as kept: the take and whether it plays along.
    public struct Kept: Sendable {
        /// The take.
        public let take: Take
        /// Whether it plays along with the song.
        public let isHeard: Bool
        /// When it was recorded.
        public let recordedAt: Date
    }

    /// A take the journal keeps whose sound can't be played: listed so the
    /// person can delete it.
    public struct Unplayable: Sendable, Identifiable {
        /// Why its sound can't be played.
        public enum Reason: Sendable {
            /// Its file isn't beside the song: the song's drive is another,
            /// or the library open a copy without it.
            case missing
            /// Its file is there, but not a sound that can be read.
            case unreadable
        }

        /// The take's identity.
        public let id: UUID
        /// When it was recorded.
        public let recordedAt: Date
        /// Why it can't be played.
        public let reason: Reason

        /// The take `id`, recorded at `recordedAt`, which can't be played
        /// for `reason`.
        public init(id: UUID, recordedAt: Date, reason: Reason) {
            self.id = id
            self.recordedAt = recordedAt
            self.reason = reason
        }
    }

    /// A song's takes as read.
    public struct Loaded: Sendable {
        /// The takes that play, in the journal's order.
        public let kept: [Kept]
        /// The takes whose sound couldn't be read, in the journal's order.
        public let unplayable: [Unplayable]
    }

    /// The sounds of `takes`, the journal's rows of the person `person`'s
    /// takes of the song in `songFolder`, read at `sampleRate`. A take in
    /// `known` (loaded before at `sampleRate`) comes back as itself, its
    /// sound shared rather than read again.
    public static func load(
        _ takes: [TakeFacts], recordedBy person: UUID, from songFolder: URL, sampleRate: Double,
        reusing known: [UUID: Take] = [:]
    ) -> Loaded {
        let folder = folder(recordedBy: person, in: songFolder)
        var kept: [Kept] = []
        var unplayable: [Unplayable] = []
        for row in takes {
            switch known[row.id].map(Read.played) ?? take(row, in: folder, at: sampleRate) {
            case .played(let take):
                kept.append(Kept(take: take, isHeard: row.isHeard, recordedAt: row.recordedAt))
            case .unplayable(let reason):
                unplayable.append(
                    Unplayable(id: row.id, recordedAt: row.recordedAt, reason: reason))
            }
        }
        return Loaded(kept: kept, unplayable: unplayable)
    }

    /// A take's sound as read: the take, or why it can't be played.
    private enum Read {
        case played(Take)
        case unplayable(Unplayable.Reason)
    }

    /// The take `row` keeps, its sound read from `folder` at `sampleRate`,
    /// or why it can't be played. A row the player can't place, starting
    /// where placing it overflows or at a speed it never plays, can't be
    /// played either.
    private static func take(_ row: TakeFacts, in folder: URL, at sampleRate: Double) -> Read {
        let file = sound(of: row.id, in: folder)
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
            return .unplayable(.missing)
        }
        guard (0...Int(Int32.max)).contains(row.sourceStartStemFrame),
            PracticeRenderer.speedRange.contains(row.speed)
        else { return .unplayable(.unreadable) }
        let audio: AudioSamples
        do {
            audio = try AudioFile.load(file)
        } catch {
            return .unplayable(.unreadable)
        }
        guard let samples = audio.channels.first else { return .unplayable(.unreadable) }
        return .played(
            Take(
                samples: Take.resampled(samples, from: audio.sampleRate, to: sampleRate),
                sourceStart: row.sourceStartStemFrame, speed: row.speed, pitch: row.pitch,
                id: row.id))
    }

    /// Why a take wasn't saved: its song's folder, or the library, gone,
    /// as its save throws, or the disk's reason, read from what it threw.
    public enum SaveFailure: Error, Equatable {
        /// The song's folder is gone: moved to the Trash, or elsewhere in
        /// Finder. A take is never saved into a folder made again for it,
        /// which would hold nothing else of the song.
        case songFolderGone
        /// The library's folder of songs is gone with it: its drive
        /// disconnected, or the library moved in Finder.
        case libraryGone
        /// The disk is full.
        case diskFull
        /// A folder it's saved in can't be changed: locked, without
        /// permission, or on a read-only drive.
        case notAllowed
        /// Anything else.
        case unexpected

        /// Why a take's save that threw `error` failed.
        public init(_ error: any Error) {
            if let failure = error as? SaveFailure {
                self = failure
                return
            }
            self =
                switch FileWriteFailure(error) {
                case .diskFull: .diskFull
                case .notAllowed: .notAllowed
                case .other: .unexpected
                }
        }

        /// Why the take wasn't saved and what to do, ending a sentence
        /// that names it: "couldn't be saved: the song's folder is gone…".
        public var explanation: String {
            switch self {
            case .songFolderGone:
                "couldn't be saved: the song's folder is gone, moved in Finder or to the Trash. "
                    + "Put the folder back in your library to record along with it again."
            case .libraryGone:
                "couldn't be saved: your library's folder can't be found, as its drive is "
                    + "disconnected or the folder was moved. Connect the drive, or put the "
                    + "folder back, then record it again."
            case .diskFull:
                "couldn't be saved: your Mac is out of space. Free up some space, then record "
                    + "it again."
            case .notAllowed:
                "couldn't be saved, as your library's folder, or a folder in it, can't be "
                    + "changed: it's locked, you can't write to it, or its drive is read-only. "
                    + "Check with File › Get Info in Finder, then record it again."
            case .unexpected:
                "couldn't be saved. Check that your Mac has free space and your library's "
                    + "drive is connected, then record it again."
            }
        }
    }

    /// Saves the sound of `take` (at `sampleRate`) as the person
    /// `person`'s, recorded at `recordedAt` (as it stopped, though saved
    /// after), and dated so; returns its row for the journal to keep,
    /// heard. Saved again, it replaces itself. Throws
    /// ``SaveFailure/songFolderGone`` when the song's folder is gone, and
    /// ``SaveFailure/libraryGone`` when the library's songs went with it.
    public static func save(
        _ take: Take, recordedBy person: UUID, at recordedAt: Date = .now, in songFolder: URL,
        sampleRate: Double
    ) throws -> TakeFacts {
        let folder = folder(recordedBy: person, in: songFolder)
        do {
            try makeFolder(takesFolder(of: songFolder))
        } catch SaveFailure.songFolderGone {
            throw whyGone(songFolder)
        }
        try makeFolder(folder)
        let file = sound(of: take.id, in: folder)
        try AudioFile.write(
            AudioSamples(channels: [take.samples], sampleRate: sampleRate), to: file, as: .flac)
        // Dated as it stopped: a take of someone removed meanwhile goes
        // with the rest of theirs (``deleteTakes(recordedBy:until:in:)``).
        try FileManager.default.setAttributes(
            [.modificationDate: recordedAt], ofItemAtPath: file.path(percentEncoded: false))
        return TakeFacts(
            id: take.id, sourceStartStemFrame: take.sourceStart, speed: take.speed,
            pitch: take.pitch, recordedAt: recordedAt)
    }

    /// Deletes the sound of the person `person`'s take `id`, before its row
    /// goes: one whose sound can't be removed stays listed, rather than its
    /// sound staying on the disk where no one can see it. A sound gone
    /// already counts as deleted.
    public static func delete(_ id: UUID, recordedBy person: UUID, in songFolder: URL) throws {
        try deleteSound(at: sound(of: id, in: folder(recordedBy: person, in: songFolder)))
    }

    /// Deletes the take's sound at `file`; one gone already counts as
    /// deleted.
    public static func deleteSound(at file: URL) throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            // Gone already: only its row is left.
        }
    }

    /// Why the song's folder `songFolder` is gone: alone, or with the
    /// library's folder of songs it was in, as a drive disconnected takes
    /// them.
    private static func whyGone(_ songFolder: URL) -> SaveFailure {
        let songs = songFolder.deletingLastPathComponent().path(percentEncoded: false)
        return FileManager.default.fileExists(atPath: songs) ? .songFolderGone : .libraryGone
    }

    /// Makes the folder at `url`, unless it's there, never the folder it is
    /// in: there's no moment between a look at the song's folder and the
    /// making of its takes folder in which it could go and be made again,
    /// to hold a take and nothing else of the song. Throws
    /// ``SaveFailure/songFolderGone`` when the folder it is in is gone.
    private static func makeFolder(_ url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            // There already: the song's takes were saved here before.
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            throw SaveFailure.songFolderGone
        }
    }

    /// Deletes the sounds of the takes of the song the person `person`
    /// recorded until `date`, as they were removed then, with everything
    /// else in their folder from before it, and their folder once it's
    /// empty. Each goes by its file's date, which a take's is as it
    /// stopped, so one recorded since `date` is kept: someone restored on
    /// another Mac under the same ID may record into this library. A
    /// folder that can't be read, which may be for a moment, throws,
    /// nothing of theirs deleted, for the next opening to try again.
    static func deleteTakes(recordedBy person: UUID, until date: Date, in songFolder: URL) throws {
        let folder = folder(recordedBy: person, in: songFolder)
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: folder.path(percentEncoded: false))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // They recorded none along with this song.
            return
        }
        for name in names {
            let file = folder.appending(path: name)
            if try isFromBefore(date, file) { try deleteSound(at: file) }
        }
        // Only an empty folder goes: one holding a take since, or that
        // can't go, is left, and holds nothing of theirs from before.
        _ = rmdir(folder.path(percentEncoded: false))
    }

    /// Whether the file at `url` was last changed before `date`; false when
    /// it isn't there or its date can't be read, so it's kept.
    private static func isFromBefore(_ date: Date, _ url: URL) throws -> Bool {
        let changed: Date?
        do {
            changed = try url.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return false
        }
        return changed.map { $0 <= date } ?? false
    }

    /// The song's takes folder, which holds each person's.
    private static func takesFolder(of songFolder: URL) -> URL {
        songFolder.appending(path: "takes", directoryHint: .isDirectory)
    }

    /// The folder holding the sounds of the takes of the song in
    /// `songFolder` the person `person` recorded.
    public static func folder(recordedBy person: UUID, in songFolder: URL) -> URL {
        takesFolder(of: songFolder).appending(path: person.uuidString, directoryHint: .isDirectory)
    }

    /// The sound of the person `person`'s take `id` of the song in
    /// `songFolder`.
    public static func sound(of id: UUID, recordedBy person: UUID, in songFolder: URL) -> URL {
        sound(of: id, in: folder(recordedBy: person, in: songFolder))
    }

    private static func sound(of id: UUID, in folder: URL) -> URL {
        folder.appending(path: "\(id.uuidString).flac")
    }

    /// The takes' sounds in `folder`, one person's, by their names: a
    /// file named for no take is none.
    private static func soundCount(in folder: URL) -> Int {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: folder.path(percentEncoded: false))
        } catch {
            // No folder, or one that can't be read: no takes to count.
            return 0
        }
        return names.count { name in
            name.hasSuffix(".flac") && UUID(uuidString: String(name.dropLast(5))) != nil
        }
    }

    /// Each person who keeps takes of the song: by the folders in its
    /// takes folder named for a person's ID.
    private static func peopleIn(_ songFolder: URL) -> [UUID] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: takesFolder(of: songFolder).path(percentEncoded: false))
        } catch {
            // No takes folder, or one that can't be read: no takes to count.
            return []
        }
        return names.compactMap(UUID.init(uuidString:))
    }
}

/// Everyone's takes of a song, counted by their sounds, for what goes with
/// its folder: never listed. A sound the journal doesn't list, recorded
/// under a journal set aside or in another library's, goes too.
extension TakeFiles {
    /// How many takes the song keeps, everyone's, by their sounds: all that
    /// go with its folder. Those of the person `practicing` are theirs,
    /// and those of the rest of `people`, the people now, others'; anyone
    /// else's (someone removed) and, with nobody practicing, everyone's,
    /// are nobody's in particular.
    public static func count(
        in songFolder: URL, practicing: UUID?, among people: Set<UUID>
    ) -> TakeCount {
        var (all, yours, others, otherPeople) = (0, 0, 0, 0)
        for person in peopleIn(songFolder) {
            let count = soundCount(in: folder(recordedBy: person, in: songFolder))
            all += count
            guard let practicing, count > 0 else { continue }
            if person == practicing {
                yours = count
            } else if people.contains(person) {
                others += count
                otherPeople += 1
            }
        }
        return TakeCount(all: all, yours: yours, others: others, otherPeople: otherPeople)
    }
}
