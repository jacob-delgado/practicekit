import AVFoundation
import Analysis
import Audio
import Foundation
import Library
import Separation

/// Splits a song into stems. ``StemSeparator`` is the real one; tests use a
/// stand-in so they need no model.
public protocol StemSeparating: Sendable {
    /// The four stems of `audio`, reporting progress from 0 to 1.
    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples]
}

extension StemSeparator: StemSeparating {}

/// Where an import is, in the order the stages happen.
public enum ImportStage: Equatable, Sendable {
    /// Decoding the file.
    case reading
    /// Separating the instruments; the fraction done, 0 to 1.
    case separating(Double)
    /// Finding the tempo and tuning.
    case analyzing
    /// Writing the stems and info into the library.
    case saving
}

/// Brings one song file into the library the way `make_practice_tracks.py`
/// did: separated stems in `<library>/<song>/stems` and the tempo and tuning
/// in `info.json`. The song is assembled in a hidden folder and moved into
/// place last, so the library never shows a half-imported song.
public struct SongImporter: Sendable {
    /// Why a file could not be imported.
    public enum Failure: Error, Equatable {
        /// The file is not audio the Mac can decode.
        case unreadable
    }

    private static let audioExtensions: Set<String> = [
        "m4a", "mp3", "wav", "flac", "aiff", "aif", "aac", "caf",
    ]

    private let library: LibraryLocation
    private let separator: any StemSeparating

    /// An importer adding songs to `library`, separating them with `separator`.
    public init(library: LibraryLocation, separator: any StemSeparating) {
        self.library = library
        self.separator = separator
    }

    private static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]

    /// Whether `file` is a kind of audio or video file the importer reads.
    public static func canImport(_ file: URL) -> Bool {
        let fileExtension = file.pathExtension.lowercased()
        return audioExtensions.contains(fileExtension) || videoExtensions.contains(fileExtension)
    }

    /// Whether `file` is a video, whose sound is what gets imported.
    public static func isVideo(_ file: URL) -> Bool {
        videoExtensions.contains(file.pathExtension.lowercased())
    }

    /// About how many bytes the stems of `file` will take: four stereo
    /// 24-bit stems at the file's length, which FLAC stores in roughly 60%
    /// of that. Nil when the file cannot be read.
    public static func estimatedStemBytes(for file: URL) -> Int64? {
        let audio: AVAudioFile
        do {
            audio = try AVAudioFile(forReading: file)
        } catch {
            return nil
        }
        let seconds = Double(audio.length) / audio.fileFormat.sampleRate
        let uncompressed = seconds * 44_100 * 2 * 3 * Double(Stem.allCases.count)
        return Int64((uncompressed * 0.6).rounded())
    }

    /// The folder a song from `file` lives in: named for the file, as the
    /// script named it.
    public func destination(for file: URL) -> URL {
        library.folder.appending(
            path: file.deletingPathExtension().lastPathComponent, directoryHint: .isDirectory)
    }

    /// Whether the song from `file` is already in the library with all its
    /// stems, so importing it again would only repeat the work.
    public func isImported(_ file: URL) -> Bool {
        StemFiles.find(in: destination(for: file).appending(path: "stems")) != nil
    }

    /// Imports `file`, reporting each stage, and returns the song's folder.
    /// The tempo and tuning are found first, in seconds, and reported to
    /// `found` while the minutes of separation run. Cancelling the task
    /// stops before anything is written.
    public func importSong(
        from file: URL, stage: @escaping @Sendable (ImportStage) -> Void = { _ in },
        found: @escaping @Sendable (SongInfo) -> Void = { _ in },
        stemSaved: @escaping @Sendable (Stem) -> Void = { _ in }
    ) async throws -> URL {
        stage(.reading)
        let audio = try read(file)
        let tags = await SongTags.read(from: file)
        try Task.checkCancellation()
        stage(.analyzing)
        let info = SongInfo(
            tempoBPM: Tempo.estimate(of: audio), tuningOffset: Tuning.offset(of: audio),
            title: tags.title, artist: tags.artist, album: tags.album)
        found(info)
        try Task.checkCancellation()
        stage(.separating(0))
        let stems = try await separator.separate(audio) { stage(.separating($0)) }
        try Task.checkCancellation()
        stage(.saving)
        return try save(stems, info: info, artwork: tags.artwork, for: file, stemSaved: stemSaved)
    }

    private func read(_ file: URL) throws -> AudioSamples {
        do {
            return try AudioFile.load(file)
        } catch {
            throw Failure.unreadable
        }
    }

    private func save(
        _ stems: [Stem: AudioSamples], info: SongInfo, artwork: Data?, for file: URL,
        stemSaved: (Stem) -> Void
    ) throws -> URL {
        let fileManager = FileManager.default
        let staging = library.folder.appending(path: ".importing/\(UUID().uuidString)")
        defer { fileManager.removeWorkingItem(at: staging) }
        try StemWriter.write(stems, to: staging.appending(path: "stems"), written: stemSaved)
        let song = destination(for: file)
        try fileManager.createDirectory(at: song, withIntermediateDirectories: true)
        let stemsFolder = song.appending(path: "stems")
        if fileManager.fileExists(atPath: stemsFolder.path(percentEncoded: false)) {
            try fileManager.removeItem(at: stemsFolder)
        }
        try fileManager.moveItem(at: staging.appending(path: "stems"), to: stemsFolder)
        try info.save(to: song.appending(path: "info.json"))
        if let artwork {
            try artwork.write(
                to: song.appending(path: CoverArt.fileName(for: artwork)), options: .atomic)
        }
        return song
    }
}
