import Audio
import Foundation
import Library
import Synchronization

/// A song's takes, kept beside it, each person's apart in a folder of
/// their own in the song's `takes` folder, named for their ID: each take's
/// sound as 24-bit FLAC, and `takes.json` beside the sounds saying where
/// each belongs, the speed it was recorded at, when, and whether it is
/// heard. A take is only ever its own person's: none is listed, played,
/// changed or shared for anyone else.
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

    /// Held while the list of takes is read, changed and written, so a take
    /// saved off the main actor and a change made on it never write over
    /// each other.
    private static let listLock = Mutex(())

    private struct Entry: Codable {
        let id: UUID
        let sourceStart: Int
        let speed: Double
        let recordedAt: Date
        var isHeard: Bool

        /// Whether the take can be played at all: a damaged or hand-edited
        /// entry could start where placing it overflows, or at a speed the
        /// player never plays. Such an entry is left in the file, unread.
        var isPlayable: Bool {
            (0...Int(Int32.max)).contains(sourceStart)
                && PracticeRenderer.speedRange.contains(speed)
        }
    }

    /// A song's takes as read.
    public struct Loaded: Sendable {
        /// The takes that play, oldest first.
        public let kept: [Kept]
        /// The takes whose sound couldn't be read, oldest first: listed so
        /// the person can delete them.
        public let unreadable: [Listed]
    }

    /// The takes of the song the person `person` recorded; one that can't
    /// be played is left out. A take in `known` (loaded before at
    /// `sampleRate`) comes back as itself, its sound shared rather than
    /// read again. A damaged list of takes is set aside
    /// (``SongFile/read(_:from:decoder:)``).
    public static func load(
        recordedBy person: UUID, from songFolder: URL, sampleRate: Double,
        reusing known: [UUID: Take] = [:]
    ) throws(SongFile.Failure) -> Loaded {
        let folder = folder(recordedBy: person, in: songFolder)
        var kept: [Kept] = []
        var unreadable: [Listed] = []
        for entry in try entries(in: folder) where entry.isPlayable {
            if let take = known[entry.id] ?? take(entry, in: folder, at: sampleRate) {
                kept.append(Kept(take: take, isHeard: entry.isHeard, recordedAt: entry.recordedAt))
            } else {
                unreadable.append(listed(entry, in: folder))
            }
        }
        return Loaded(kept: kept, unreadable: unreadable)
    }

    /// The take `entry` lists, its sound read from `folder` at
    /// `sampleRate`; nil when its sound can't be read.
    private static func take(_ entry: Entry, in folder: URL, at sampleRate: Double) -> Take? {
        let audio: AudioSamples
        do {
            audio = try AudioFile.load(sound(of: entry.id, in: folder))
        } catch {
            return nil
        }
        guard let samples = audio.channels.first else { return nil }
        return Take(
            samples: Take.resampled(samples, from: audio.sampleRate, to: sampleRate),
            sourceStart: entry.sourceStart, speed: entry.speed, id: entry.id)
    }

    /// A take as listed, without reading its sound: for sharing it.
    public struct Listed: Sendable {
        /// The take's identity.
        public let id: UUID
        /// When it was recorded.
        public let recordedAt: Date
        /// The song's speed while recording.
        public let speed: Double
        /// Its sound file.
        public let file: URL
    }

    /// The takes of the song the person `person` recorded that can be
    /// played, oldest first, without reading their sound: for a list of
    /// songs, so a list of takes that can't be read counts as none, and is
    /// left for the song's own screen to say.
    public static func list(recordedBy person: UUID, in songFolder: URL) -> [Listed] {
        let folder = folder(recordedBy: person, in: songFolder)
        return playableEntries(in: folder).map { listed($0, in: folder) }
    }

    /// The entries in `folder`'s list of takes that can be played.
    private static func playableEntries(in folder: URL) -> [Entry] {
        let entries = SongFile.peek([Entry].self, from: listFile(in: folder), decoder: decoder)
        return (entries ?? []).filter(\.isPlayable)
    }

    /// Each person who keeps takes of the song: by the folders in its
    /// takes folder named for a person's ID.
    private static func peopleIn(_ songFolder: URL) -> [UUID] {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: takesFolder(of: songFolder).path(percentEncoded: false))
        } catch {
            // No takes folder, or one that can't be read: no takes to count,
            // as a list that can't be read counts as none.
            return []
        }
        return names.compactMap(UUID.init(uuidString:))
    }

    private static func listed(_ entry: Entry, in folder: URL) -> Listed {
        Listed(
            id: entry.id, recordedAt: entry.recordedAt, speed: entry.speed,
            file: sound(of: entry.id, in: folder))
    }

    /// Why a take wasn't saved, when it is the song's doing rather than the
    /// disk's.
    public enum SaveFailure: Error, Equatable {
        /// The song's folder is gone: moved to the Trash, or elsewhere in
        /// Finder. A take is never saved into a folder made again for it,
        /// which would hold nothing else of the song.
        case songFolderGone
    }

    /// Saves `take` (at `sampleRate`) as the person `person`'s, recorded
    /// at `recordedAt` (as it stopped, though saved after), heard, after
    /// their other takes of the song. A list of takes found damaged
    /// is set aside and the take starts a new one, rather than being lost:
    /// returns the name the damaged list was kept under, nil when the list
    /// was sound. Throws ``SaveFailure/songFolderGone`` when the song's
    /// folder is gone.
    public static func save(
        _ take: Take, recordedBy person: UUID, at recordedAt: Date = .now, in songFolder: URL,
        sampleRate: Double
    ) throws -> String? {
        let folder = folder(recordedBy: person, in: songFolder)
        try makeFolder(takesFolder(of: songFolder))
        try makeFolder(folder)
        try AudioFile.write(
            AudioSamples(channels: [take.samples], sampleRate: sampleRate),
            to: sound(of: take.id, in: folder), as: .flac)
        let entry = Entry(
            id: take.id, sourceStart: take.sourceStart, speed: take.speed,
            recordedAt: recordedAt, isHeard: true)
        do {
            try changeList(in: folder) { $0.append(entry) }
            return nil
        } catch SongFile.Failure.damaged(let setAside) {
            try changeList(in: folder) { $0.append(entry) }
            return setAside
        }
    }

    /// Makes the person `person`'s take `id` play along, or not.
    public static func setHeard(
        _ heard: Bool, for id: UUID, recordedBy person: UUID, in songFolder: URL
    ) throws {
        try changeList(in: folder(recordedBy: person, in: songFolder)) { all in
            for index in all.indices where all[index].id == id { all[index].isHeard = heard }
        }
    }

    /// Deletes the person `person`'s take `id` and its sound. The sound
    /// goes first: a take whose sound can't be removed stays listed, rather
    /// than its sound staying on the disk where no one can see it.
    public static func delete(_ id: UUID, recordedBy person: UUID, in songFolder: URL) throws {
        let folder = folder(recordedBy: person, in: songFolder)
        do {
            try FileManager.default.removeItem(at: sound(of: id, in: folder))
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            // Its sound is gone already: only its place in the list is left.
        }
        try changeList(in: folder) { all in all.removeAll { $0.id == id } }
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

    /// Deletes the takes of the song the person `person` recorded until
    /// `date`, as they were removed then, with everything else in their
    /// folder from before it (a list set aside as damaged, the sound of a
    /// take whose save failed), and their folder once it's empty. The list
    /// is read as it is now, under the lock, so a take saved since is
    /// kept, as one recorded since `date` is: someone restored on another
    /// Mac under the same ID may record into this library. A list that
    /// isn't one can't say when its takes were recorded, so everything in
    /// the folder goes by its date, as with no list, the list too. One that
    /// can't be read, which may be for a moment, throws, nothing of theirs
    /// deleted and the list left as it is, for the next opening to try
    /// again. A sound goes before its place in the list, as
    /// ``delete(_:recordedBy:in:)`` does.
    static func deleteTakes(recordedBy person: UUID, until date: Date, in songFolder: URL) throws {
        let folder = folder(recordedBy: person, in: songFolder)
        try listLock.withLock { _ in
            let names: [String]
            do {
                names = try FileManager.default.contentsOfDirectory(
                    atPath: folder.path(percentEncoded: false))
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                // They recorded none along with this song.
                return
            }
            let listed = try entriesAsTheyAre(in: folder)
            let going = Set((listed ?? []).filter { $0.recordedAt <= date }.map(\.id))
            let kept = (listed ?? []).filter { !going.contains($0.id) }
            var keptNames = Set(kept.map { sound(of: $0.id, in: folder).lastPathComponent })
            // A list read is written below; one that isn't goes by its date.
            if listed != nil { keptNames.insert(listFile(in: folder).lastPathComponent) }
            for name in names where !keptNames.contains(name) {
                let file = folder.appending(path: name)
                let isListedGoing = going.contains { sound(of: $0, in: folder) == file }
                if try isListedGoing || isFromBefore(date, file) { try removeIfThere(file) }
            }
            if let listed, kept.count < listed.count {
                if kept.isEmpty {
                    try removeIfThere(listFile(in: folder))
                } else {
                    try write(kept, in: folder)
                }
            }
            // Only an empty folder goes: one holding a take since, or that
            // can't go, is left, and holds nothing of theirs from before.
            _ = rmdir(folder.path(percentEncoded: false))
        }
    }

    /// The takes listed in `folder`, nil when there's no list or it isn't
    /// one, which says nothing of when they were recorded; throws for a
    /// list that can't be read, leaving it where it is.
    private static func entriesAsTheyAre(in folder: URL) throws -> [Entry]? {
        let data: Data
        do {
            data = try Data(contentsOf: listFile(in: folder))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // Nothing listed: anything left of theirs goes by its date.
            return nil
        }
        do {
            return try decoder.decode([Entry].self, from: data)
        } catch is DecodingError {
            // Damaged: unreadable to anyone, so it goes by its date too.
            return nil
        }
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

    /// Removes the file at `url`, if it's there.
    private static func removeIfThere(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            // Gone already.
        }
    }

    /// Reads the list of takes in `folder`, one person's, applies `change`
    /// and writes it back, one change at a time.
    private static func changeList(in folder: URL, _ change: (inout [Entry]) -> Void) throws {
        try listLock.withLock { _ in
            var all = try entries(in: folder)
            change(&all)
            try write(all, in: folder)
        }
    }

    /// The song's takes folder, which holds each person's.
    private static func takesFolder(of songFolder: URL) -> URL {
        songFolder.appending(path: "takes", directoryHint: .isDirectory)
    }

    /// The folder holding the takes of the song in `songFolder` the person
    /// `person` recorded: their sounds and the list of them.
    public static func folder(recordedBy person: UUID, in songFolder: URL) -> URL {
        takesFolder(of: songFolder).appending(path: person.uuidString, directoryHint: .isDirectory)
    }

    /// The file listing the takes of the song in `songFolder` the person
    /// `person` recorded.
    public static func listFile(recordedBy person: UUID, in songFolder: URL) -> URL {
        listFile(in: folder(recordedBy: person, in: songFolder))
    }

    private static func listFile(in folder: URL) -> URL {
        folder.appending(path: "takes.json")
    }

    private static func sound(of id: UUID, in folder: URL) -> URL {
        folder.appending(path: "\(id.uuidString).flac")
    }

    private static func entries(in folder: URL) throws(SongFile.Failure) -> [Entry] {
        try SongFile.read([Entry].self, from: listFile(in: folder), decoder: decoder) ?? []
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func write(_ entries: [Entry], in folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(entries).write(to: listFile(in: folder), options: .atomic)
    }
}

/// Everyone's takes of a song, counted, for what goes with its folder and
/// to say others' show only to them: never listed.
extension TakeFiles {
    /// The takes a song keeps, all of which go with its folder, by who
    /// recorded them.
    public struct Count: Equatable, Sendable {
        /// Every take, whoever's.
        public let all: Int
        /// The person practicing's.
        public let yours: Int
        /// The other people's, among the people now.
        public let others: Int
        /// How many of the other people recorded them.
        public let otherPeople: Int

        /// `all` takes, `yours` of them the person practicing's, `others`
        /// by `otherPeople` other people among the people now.
        public init(all: Int, yours: Int, others: Int, otherPeople: Int) {
            self.all = all
            self.yours = yours
            self.others = others
            self.otherPeople = otherPeople
        }
    }

    /// How many takes the song keeps, everyone's, as ``list(recordedBy:in:)``
    /// lists each person's: all that go with its folder. Those of the
    /// person `practicing` are theirs, and those of the rest of `people`,
    /// the people now, others'; anyone else's (someone removed) and, with
    /// nobody practicing, everyone's, are nobody's in particular.
    public static func count(
        in songFolder: URL, practicing: UUID?, among people: Set<UUID>
    ) -> Count {
        var (all, yours, others, otherPeople) = (0, 0, 0, 0)
        for person in peopleIn(songFolder) {
            let count = playableEntries(in: folder(recordedBy: person, in: songFolder)).count
            all += count
            guard let practicing, count > 0 else { continue }
            if person == practicing {
                yours = count
            } else if people.contains(person) {
                others += count
                otherPeople += 1
            }
        }
        return Count(all: all, yours: yours, others: others, otherPeople: otherPeople)
    }

    /// Whether anyone of `people`, the people now, but the person `person`
    /// keeps takes of the song in `songFolder`, which only they see.
    public static func othersRecorded(
        besides person: UUID, among people: Set<UUID>, in songFolder: URL
    ) -> Bool {
        peopleIn(songFolder).contains { other in
            other != person && people.contains(other)
                && !playableEntries(in: folder(recordedBy: other, in: songFolder)).isEmpty
        }
    }
}
