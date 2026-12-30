import Audio
import Foundation
import Library
import PracticeVocabulary
import Synchronization
import Testing

/// A throwaway folder for one test, removed when the test's `defer` runs,
/// and what the journal would know of the songs written in it.
final class TemporaryFolder: Sendable {
    let url: URL
    /// The songs written, as the journal would know them.
    private let known = Mutex<[SongID: SongFacts]>([:])

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "LibraryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// Writes `contents` at a path relative to the folder, creating parents.
    @discardableResult
    func write(_ contents: String = "", at relativePath: String) throws -> URL {
        let file = url.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
        return file
    }

    /// Writes empty files for the four stems with the given extension in
    /// the folder at `stemsPath`.
    func writeStems(in stemsPath: String, fileExtension: String) throws {
        for stem in ["drums", "bass", "other", "vocals"] {
            try write(at: "\(stemsPath)/\(stem).\(fileExtension)")
        }
    }

    /// Writes the four stems in the folder at `stemsPath` as import does,
    /// a fifth of a second of silence in FLAC each (Core Audio leaves a
    /// FLAC of one packet unmarked), tagged as stored at `storedGain`, or
    /// untagged when nil, as before PracticeKit kept it with them.
    func writeTracks(in stemsPath: String, storedGain: Decibels?) throws {
        let folder = url.appending(path: stemsPath)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let silence = [Float](repeating: 0, count: 8_820)
        for stem in Stem.allCases {
            let file = folder.appending(path: "\(stem.rawValue).flac")
            try AudioFile.write(
                AudioSamples(channels: [silence, silence], sampleRate: 44_100), to: file,
                as: .flac)
            if let storedGain { try StemFiles.tag(file, storedAt: storedGain) }
        }
    }

    /// A song's folder in the library, `Songs/<id>`, relative to the folder.
    func songPath(_ id: SongID) -> String {
        "Songs/\(id.folderName)"
    }

    /// Writes a song as the library keeps it: `Songs/<id>/`, with its four
    /// stems (``writeTracks(in:storedGain:)``) in a `stems-<uuid>` folder
    /// unless `stems` is false, tagged as stored at `storedGain`, and notes
    /// what the journal would know of it: `title`, its `artist` and those
    /// stems.
    @discardableResult
    func writeSong(
        _ id: SongID = SongID(), title: String = "Song", artist: String? = nil,
        stems: Bool = true, storedGain: Decibels? = Decibels(0), tempo: SongTempo = SongTempo()
    ) throws -> SongID {
        try FileManager.default.createDirectory(
            at: url.appending(path: songPath(id)), withIntermediateDirectories: true)
        let stemsID = UUID()
        if stems {
            try writeTracks(
                in: "\(songPath(id))/stems-\(stemsID.uuidString)", storedGain: storedGain)
        }
        known.withLock {
            $0[id] = SongFacts(
                title: title, artist: artist, album: nil, recordingSeconds: 180,
                recordingTuningSemitones: nil, stemsID: stemsID, tempo: tempo)
        }
        return id
    }

    /// What the journal would know of the songs written.
    var facts: [SongID: SongFacts] { known.withLock { $0 } }

    /// The library in the folder.
    var library: LibraryLocation { LibraryLocation(folder: url) }

    /// The library's songs, as a window lists them: its folders, joined
    /// to what the journal would know.
    func songs() throws -> [Song] {
        try LibraryScanner.scan(in: library).songs(knowing: facts)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
