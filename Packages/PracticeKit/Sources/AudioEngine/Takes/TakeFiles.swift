import Audio
import Foundation
import Library
import Synchronization

/// A song's takes, kept beside it: each take's sound as 24-bit FLAC in the
/// song's `takes` folder, and `takes/takes.json` saying where each belongs,
/// the speed it was recorded at, when, and whether it is heard.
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

    /// The song's takes; one that can't be played is left out. A take in
    /// `known` (loaded before at `sampleRate`) comes back as itself, its
    /// sound shared rather than read again. A damaged list of takes is set
    /// aside (``SongFile/read(_:from:decoder:)``).
    public static func load(
        from songFolder: URL, sampleRate: Double, reusing known: [UUID: Take] = [:]
    ) throws(SongFile.Failure) -> Loaded {
        var kept: [Kept] = []
        var unreadable: [Listed] = []
        for entry in try entries(in: songFolder) where entry.isPlayable {
            if let take = known[entry.id] ?? take(entry, in: songFolder, at: sampleRate) {
                kept.append(Kept(take: take, isHeard: entry.isHeard, recordedAt: entry.recordedAt))
            } else {
                unreadable.append(listed(entry, in: songFolder))
            }
        }
        return Loaded(kept: kept, unreadable: unreadable)
    }

    /// The take `entry` lists, its sound read at `sampleRate`; nil when its
    /// sound can't be read.
    private static func take(_ entry: Entry, in songFolder: URL, at sampleRate: Double) -> Take? {
        let audio: AudioSamples
        do {
            audio = try AudioFile.load(sound(of: entry.id, in: songFolder))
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

    /// The song's takes that can be played, oldest first, without reading
    /// their sound: for a list of songs, so a list of takes that can't be
    /// read counts as none, and is left for the song's own screen to say.
    public static func list(in songFolder: URL) -> [Listed] {
        let entries = SongFile.peek([Entry].self, from: index(in: songFolder), decoder: decoder)
        return (entries ?? []).filter(\.isPlayable).map { listed($0, in: songFolder) }
    }

    private static func listed(_ entry: Entry, in songFolder: URL) -> Listed {
        Listed(
            id: entry.id, recordedAt: entry.recordedAt, speed: entry.speed,
            file: sound(of: entry.id, in: songFolder))
    }

    /// Why a take wasn't saved, when it is the song's doing rather than the
    /// disk's.
    public enum SaveFailure: Error, Equatable {
        /// The song's folder is gone: moved to the Trash, or elsewhere in
        /// Finder. A take is never saved into a folder made again for it,
        /// which would hold nothing else of the song.
        case songFolderGone
    }

    /// Saves `take` (at `sampleRate`), heard, after the song's other takes.
    /// A list of takes found damaged is set aside and the take starts a new
    /// one, rather than being lost: returns the name the damaged list was
    /// kept under, nil when the list was sound. Throws
    /// ``SaveFailure/songFolderGone`` when the song's folder is gone.
    public static func save(
        _ take: Take, in songFolder: URL, sampleRate: Double
    ) throws -> String? {
        guard FileManager.default.fileExists(atPath: songFolder.path(percentEncoded: false)) else {
            throw SaveFailure.songFolderGone
        }
        try FileManager.default.createDirectory(
            at: folder(in: songFolder), withIntermediateDirectories: true)
        try AudioFile.write(
            AudioSamples(channels: [take.samples], sampleRate: sampleRate),
            to: sound(of: take.id, in: songFolder), as: .flac)
        let entry = Entry(
            id: take.id, sourceStart: take.sourceStart, speed: take.speed,
            recordedAt: .now, isHeard: true)
        do {
            try changeList(in: songFolder) { $0.append(entry) }
            return nil
        } catch SongFile.Failure.damaged(let setAside) {
            try changeList(in: songFolder) { $0.append(entry) }
            return setAside
        }
    }

    /// Makes take `id` play along, or not.
    public static func setHeard(_ heard: Bool, for id: UUID, in songFolder: URL) throws {
        try changeList(in: songFolder) { all in
            for index in all.indices where all[index].id == id { all[index].isHeard = heard }
        }
    }

    /// Deletes take `id` and its sound. The sound goes first: a take whose
    /// sound can't be removed stays listed, rather than its sound staying
    /// on the disk where no one can see it.
    public static func delete(_ id: UUID, in songFolder: URL) throws {
        do {
            try FileManager.default.removeItem(at: sound(of: id, in: songFolder))
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            // Its sound is gone already: only its place in the list is left.
        }
        try changeList(in: songFolder) { all in all.removeAll { $0.id == id } }
    }

    /// Reads the song's list of takes, applies `change` and writes it back,
    /// one change at a time.
    private static func changeList(
        in songFolder: URL, _ change: (inout [Entry]) -> Void
    ) throws {
        try listLock.withLock { _ in
            var all = try entries(in: songFolder)
            change(&all)
            try write(all, in: songFolder)
        }
    }

    private static func folder(in songFolder: URL) -> URL {
        songFolder.appending(path: "takes", directoryHint: .isDirectory)
    }

    private static func sound(of id: UUID, in songFolder: URL) -> URL {
        folder(in: songFolder).appending(path: "\(id.uuidString).flac")
    }

    /// The file listing the takes of the song in `songFolder`.
    public static func index(in songFolder: URL) -> URL {
        folder(in: songFolder).appending(path: "takes.json")
    }

    private static func entries(in songFolder: URL) throws(SongFile.Failure) -> [Entry] {
        try SongFile.read([Entry].self, from: index(in: songFolder), decoder: decoder) ?? []
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func write(_ entries: [Entry], in songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(entries).write(to: index(in: songFolder), options: .atomic)
    }
}
