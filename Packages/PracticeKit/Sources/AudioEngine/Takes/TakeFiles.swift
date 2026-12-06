import Audio
import Foundation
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

    /// The song's takes, oldest first; a take whose sound can't be read, or
    /// that can't be played, is left out. A take in `known` (loaded before
    /// at `sampleRate`) comes back as itself, its sound shared rather than
    /// read again.
    public static func load(
        from songFolder: URL, sampleRate: Double, reusing known: [UUID: Take] = [:]
    ) -> [Kept] {
        entries(in: songFolder).filter(\.isPlayable).compactMap { entry in
            if let take = known[entry.id] {
                return Kept(take: take, isHeard: entry.isHeard, recordedAt: entry.recordedAt)
            }
            guard let audio = try? AudioFile.load(sound(of: entry.id, in: songFolder)),
                let samples = audio.channels.first
            else { return nil }
            let take = Take(
                samples: Take.resampled(samples, from: audio.sampleRate, to: sampleRate),
                sourceStart: entry.sourceStart, speed: entry.speed, id: entry.id)
            return Kept(take: take, isHeard: entry.isHeard, recordedAt: entry.recordedAt)
        }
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
    /// their sound.
    public static func list(in songFolder: URL) -> [Listed] {
        entries(in: songFolder).filter(\.isPlayable).map { entry in
            Listed(
                id: entry.id, recordedAt: entry.recordedAt, speed: entry.speed,
                file: sound(of: entry.id, in: songFolder))
        }
    }

    /// Saves `take` (at `sampleRate`), heard, after the song's other takes.
    public static func save(_ take: Take, in songFolder: URL, sampleRate: Double) throws {
        try FileManager.default.createDirectory(
            at: folder(in: songFolder), withIntermediateDirectories: true)
        try AudioFile.write(
            AudioSamples(channels: [take.samples], sampleRate: sampleRate),
            to: sound(of: take.id, in: songFolder), as: .flac)
        try changeList(in: songFolder) { all in
            all.append(
                Entry(
                    id: take.id, sourceStart: take.sourceStart, speed: take.speed,
                    recordedAt: .now, isHeard: true))
        }
    }

    /// Makes take `id` play along, or not.
    public static func setHeard(_ heard: Bool, for id: UUID, in songFolder: URL) throws {
        try changeList(in: songFolder) { all in
            for index in all.indices where all[index].id == id { all[index].isHeard = heard }
        }
    }

    /// Deletes take `id` and its sound.
    public static func delete(_ id: UUID, in songFolder: URL) throws {
        try changeList(in: songFolder) { all in all.removeAll { $0.id == id } }
        try? FileManager.default.removeItem(at: sound(of: id, in: songFolder))
    }

    /// Reads the song's list of takes, applies `change` and writes it back,
    /// one change at a time.
    private static func changeList(
        in songFolder: URL, _ change: (inout [Entry]) -> Void
    ) throws {
        try listLock.withLock { _ in
            var all = entries(in: songFolder)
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

    private static func index(in songFolder: URL) -> URL {
        folder(in: songFolder).appending(path: "takes.json")
    }

    private static func entries(in songFolder: URL) -> [Entry] {
        guard let data = try? Data(contentsOf: index(in: songFolder)) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([Entry].self, from: data)) ?? []
    }

    private static func write(_ entries: [Entry], in songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(entries).write(to: index(in: songFolder), options: .atomic)
    }
}
