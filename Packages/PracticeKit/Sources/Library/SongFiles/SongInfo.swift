import Audio
import Foundation

/// What analysis has learned about a song, and what its file said about
/// itself, cached in its `info.json`.
public struct SongInfo: Equatable, Sendable {
    /// The song's tempo in beats per minute, its full speed: found on
    /// import, or as the person corrected it.
    public let tempoBPM: Double?
    /// The tempo in whole BPM, as runs at full speed are recorded: what
    /// Progress, the Journal and reports measure runs against.
    public var fullSpeedBPM: Int? { tempoBPM.map { Int($0.rounded()) } }
    /// Whether the person confirmed or corrected `tempoBPM`; a found tempo
    /// is an estimate until then.
    public let isTempoConfirmed: Bool
    /// The tempo found on import, which corrections are worked out from:
    /// `tempoBPM` until it is confirmed; nil when it was confirmed before
    /// the one found was kept.
    public let foundTempoBPM: Double?
    /// The tempo as Song Tempo corrects it: from the one found, or else
    /// from the full speed.
    public var tempo: CorrectableTempo {
        CorrectableTempo(
            fullSpeed: fullSpeedBPM, found: foundTempoBPM.map { Int($0.rounded()) })
    }
    /// How far the recording sits from A440; positive is sharp.
    public let tuningOffset: Semitones?
    /// The song's title: the title tag of the file it was imported from,
    /// or else that file's name, until the person renames it.
    public let title: String?
    /// The artist tag.
    public let artist: String?
    /// The album tag.
    public let album: String?
    /// How long the song plays, in seconds, as it was imported: which file
    /// is the song once its separated tracks are deleted. Nil for a song
    /// imported before it was kept.
    public let durationSeconds: Double?

    /// Info with the given values; nothing known by default. A tempo not
    /// confirmed is the one found, whatever `foundTempoBPM` says.
    public init(
        tempoBPM: Double? = nil, isTempoConfirmed: Bool = false, foundTempoBPM: Double? = nil,
        tuningOffset: Semitones? = nil, title: String? = nil, artist: String? = nil,
        album: String? = nil, durationSeconds: Double? = nil
    ) {
        self.tempoBPM = tempoBPM
        self.isTempoConfirmed = isTempoConfirmed
        self.foundTempoBPM = isTempoConfirmed ? foundTempoBPM : tempoBPM
        self.tuningOffset = tuningOffset
        self.title = title
        self.artist = artist
        self.album = album
        self.durationSeconds = durationSeconds
    }

    /// Reads `info.json`, for the library's list of songs. A missing,
    /// unreadable or damaged file means nothing is known yet, so the song is
    /// analyzed again rather than failing to load, and the file is left as
    /// it is.
    public static func load(from url: URL) -> SongInfo {
        SongFile.peek(Stored.self, from: url).map(SongInfo.init) ?? SongInfo()
    }

    /// Reads the info in `songFolder` to change it: nothing known when
    /// there is none, but an error when the folder or its file can't be
    /// read, so a save never writes empty info over what's there.
    public static func read(inSongFolder songFolder: URL) throws(SongFile.Failure) -> SongInfo {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: songFolder.path, isDirectory: &isFolder),
            isFolder.boolValue
        else { throw .unreadable }
        return try SongFile.read(Stored.self, from: url(in: songFolder)).map(SongInfo.init)
            ?? SongInfo()
    }

    private init(_ stored: Stored) {
        self.init(
            tempoBPM: stored.bpm, isTempoConfirmed: stored.bpmConfirmed,
            foundTempoBPM: stored.bpmFound, tuningOffset: stored.tuning.map(Semitones.init),
            title: stored.title, artist: stored.artist, album: stored.album,
            durationSeconds: stored.duration)
    }

    /// The info with its tempo corrected and so confirmed: worked out from
    /// the tempo found in whole BPM (``tempo``), and saved whole; nil when
    /// there is no tempo to correct and `correction` needs one.
    public func correctingTempo(_ correction: TempoCorrection) -> SongInfo? {
        tempo.tempo(of: correction).map { withTempo(Double($0)) }
    }

    /// The info with its tempo confirmed as it is.
    public func confirmingTempo() -> SongInfo {
        withTempo(tempoBPM)
    }

    private func withTempo(_ bpm: Double?) -> SongInfo {
        SongInfo(
            tempoBPM: bpm, isTempoConfirmed: true, foundTempoBPM: foundTempoBPM,
            tuningOffset: tuningOffset, title: title, artist: artist, album: album,
            durationSeconds: durationSeconds)
    }

    /// The file in a song's folder.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "info.json")
    }

    /// Writes the tempo and tuning into `info.json`, creating it and its
    /// folder if needed and keeping any other keys already there (the Python
    /// script stored more than these). The file is replaced atomically. A
    /// file that can't be read stops the save, so its other keys aren't lost;
    /// a damaged one is set aside beside the song and the info starts afresh.
    /// A found tempo never replaces one the person confirmed or corrected,
    /// which the journal's runs are kept at: importing the song again keeps
    /// the tempo it finds as the one found.
    public func save(to url: URL) throws {
        var stored = try Self.storedKeys(at: url)
        if isTempoConfirmed || stored["bpm_confirmed"] as? Bool != true {
            setTempo(in: &stored)
        } else {
            stored["bpm_found"] = tempoBPM
        }
        try write(stored, to: url)
    }

    /// Saves the info to `url`, then does `alongside`, what must change
    /// with it (the journal's runs at a song's old tempo). If that fails,
    /// `previous`, the info that was there, is saved back before the
    /// failure is passed on, so the song and what goes with it never
    /// disagree; if that fails too, ``Disagreement`` says they do.
    public func save(to url: URL, over previous: SongInfo, alongside: () throws -> Void) throws {
        try save(to: url)
        try Self.doing(alongside, orPuttingBack: previous, at: url)
    }

    /// Puts the info back at `url` as it was before `current` was saved
    /// over it, estimated again if it was, as an undo does; then does
    /// `alongside` (the journal's runs moved back). If that fails, `current`
    /// is put back before the failure is passed on, or ``Disagreement``
    /// says it couldn't be.
    public func putBack(to url: URL, over current: SongInfo, alongside: () throws -> Void) throws {
        try putBack(at: url)
        try Self.doing(alongside, orPuttingBack: current, at: url)
    }

    /// Does `change`; if it fails, puts `previous` back at `url` before
    /// passing the failure on, or throws ``Disagreement`` when that fails
    /// too.
    private static func doing(
        _ change: () throws -> Void, orPuttingBack previous: SongInfo, at url: URL
    ) throws {
        do {
            try change()
        } catch let changeFailure {
            do {
                try previous.putBack(at: url)
            } catch {
                throw Disagreement(cause: changeFailure)
            }
            throw changeFailure
        }
    }

    /// The info was saved, but what goes with it failed and the info that
    /// was there couldn't be put back: the two disagree until a save of
    /// both works.
    public struct Disagreement: Error {
        /// Why what goes with the info failed.
        public let cause: any Error
    }

    /// Saves `title` as the song's in `songFolder`, keeping all else its
    /// info holds: a song renamed keeps its folder, so its practice stays
    /// its own. A file that can't be read stops the rename, so nothing it
    /// holds is lost, and a folder gone, to the Trash say, isn't made
    /// again.
    public static func saveTitle(_ title: String, inSongFolder songFolder: URL) throws {
        let url = url(in: songFolder)
        var stored = try storedKeys(at: url)
        stored["title"] = title
        try writeKeys(stored, to: url)
    }

    /// Saves the info back as it was before a save whose other half
    /// failed, its tempo too, confirmed or not.
    private func putBack(at url: URL) throws {
        var stored = try Self.storedKeys(at: url)
        setTempo(in: &stored)
        try write(stored, to: url)
    }

    private func setTempo(in stored: inout [String: Any]) {
        stored["bpm"] = tempoBPM
        stored["bpm_confirmed"] = isTempoConfirmed ? true : nil
        // Until confirmed, the tempo is the one found.
        stored["bpm_found"] = isTempoConfirmed ? foundTempoBPM : nil
    }

    /// Writes the info's tuning, tags and length over `stored`, the file's
    /// keys. A tag or length the info doesn't have keeps the one there: a
    /// song imported again from a file with no tags keeps those it had,
    /// which its lyrics are found by.
    private func write(_ stored: [String: Any], to url: URL) throws {
        var stored = stored
        stored["tuning"] = tuningOffset?.value
        stored["title"] = title ?? stored["title"]
        stored["artist"] = artist ?? stored["artist"]
        stored["album"] = album ?? stored["album"]
        stored["duration"] = durationSeconds ?? stored["duration"]
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.writeKeys(stored, to: url)
    }

    /// Writes `keys` to `url` whole, in a folder that must be there.
    private static func writeKeys(_ keys: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(
            withJSONObject: keys, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    /// The keys in the file at `url`; none when there is no file, or a
    /// damaged one was set aside.
    private static func storedKeys(at url: URL) throws -> [String: Any] {
        do {
            return try SongFile.read(from: url, parse: keys) ?? [:]
        } catch SongFile.Failure.damaged {
            // Kept beside the song as info.damaged.json: nothing it held is lost.
            return [:]
        }
    }

    /// Every key in `data`, a JSON object.
    private static func keys(in data: Data) throws -> [String: Any] {
        guard let keys = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return keys
    }

    /// The keys `make_practice_tracks.py` writes, and the tags the app adds.
    private struct Stored: Decodable {
        let bpm: Double?
        let bpmConfirmed: Bool
        let bpmFound: Double?
        let tuning: Double?
        let title: String?
        let artist: String?
        let album: String?
        let duration: Double?

        init(from decoder: any Decoder) throws {
            let keys = try decoder.container(keyedBy: CodingKeys.self)
            bpm = try keys.decodeIfPresent(Double.self, forKey: .bpm)
            bpmConfirmed = try keys.decodeIfPresent(Bool.self, forKey: .bpmConfirmed) ?? false
            bpmFound = try keys.decodeIfPresent(Double.self, forKey: .bpmFound)
            tuning = try keys.decodeIfPresent(Double.self, forKey: .tuning)
            title = try keys.decodeIfPresent(String.self, forKey: .title)
            artist = try keys.decodeIfPresent(String.self, forKey: .artist)
            album = try keys.decodeIfPresent(String.self, forKey: .album)
            duration = try keys.decodeIfPresent(Double.self, forKey: .duration)
        }

        private enum CodingKeys: String, CodingKey {
            case bpm, tuning, title, artist, album, duration
            case bpmConfirmed = "bpm_confirmed"
            case bpmFound = "bpm_found"
        }
    }
}
