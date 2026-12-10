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
        guard let seconds = seconds(of: file) else { return nil }
        let uncompressed = seconds * 44_100 * 2 * 3 * Double(Stem.allCases.count)
        return Int64((uncompressed * 0.6).rounded())
    }

    /// How long the audio in `file` plays; nil when it can't be read.
    private static func seconds(of file: URL) -> Double? {
        let audio: AVAudioFile
        do {
            audio = try AVAudioFile(forReading: file)
        } catch {
            return nil
        }
        return Double(audio.length) / audio.fileFormat.sampleRate
    }

    /// Where a song from a file goes in the library.
    private enum Place {
        /// Its folder, holding the song already, with all its tracks.
        case imported(URL)
        /// A folder with none of its tracks: new, or the song's own whose
        /// tracks were deleted or never finished.
        case free(URL)

        var folder: URL {
            switch self {
            case .imported(let folder), .free(let folder): folder
            }
        }
    }

    /// What a song folder of a file's name holds, for that file.
    private enum Held {
        /// No song's tracks: a folder to import into.
        case nothing
        /// The file's song, with all its tracks.
        case theSong
        /// Another song of the name.
        case another
    }

    /// Songs this much apart in length are different songs of one name.
    private static let sameLengthSeconds = 0.5

    /// Where the song from `file` goes: the folder named for the file, as
    /// the script named it, unless another song of the name is there, then
    /// "Name 2", "Name 3" and on.
    private func place(for file: URL) -> Place {
        let name = file.deletingPathExtension().lastPathComponent
        let seconds = Self.seconds(of: file)
        var number = 1
        while true {
            let folder = library.folder.appending(
                path: number == 1 ? name : "\(name) \(number)", directoryHint: .isDirectory)
            switch Self.held(in: folder, forFileOf: seconds) {
            case .nothing: return .free(folder)
            case .theSong: return .imported(folder)
            case .another: number += 1
            }
        }
    }

    /// What `folder` holds for a file `seconds` long. A song as long, of
    /// the same name, is the same song; so is one whose tracks can't be
    /// measured, damaged, as importing it again repairs it. One whose
    /// tracks were deleted is told by the length kept in its info.
    private static func held(in folder: URL, forFileOf seconds: Double?) -> Held {
        guard let stems = StemFiles.find(in: folder.appending(path: "stems")) else {
            let kept = SongInfo.load(from: SongInfo.url(in: folder)).durationSeconds
            return isAnother(kept, than: seconds) ? .another : .nothing
        }
        return isAnother(Self.seconds(of: stems.url(for: .drums)), than: seconds)
            ? .another : .theSong
    }

    /// Whether lengths `held` and `seconds` are different songs': only when
    /// both are known.
    private static func isAnother(_ held: Double?, than seconds: Double?) -> Bool {
        guard let held, let seconds else { return false }
        return abs(held - seconds) >= sameLengthSeconds
    }

    /// The folder a song from `file` lives in (``songInLibrary(from:)``):
    /// named for the file, or numbered beside another song of its name.
    public func destination(for file: URL) -> URL {
        place(for: file).folder
    }

    /// The song from `file` the library already has with all its stems,
    /// named as the library lists it ("Harbor Road 2"), so importing it
    /// again would only repeat the work, or repair tracks that can't be
    /// read: a song of its name, as long. Nil when it has none; another
    /// song of the name is imported beside it.
    public func songInLibrary(from file: URL) -> String? {
        guard case .imported(let folder) = place(for: file) else { return nil }
        return folder.lastPathComponent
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
            title: tags.title, artist: tags.artist, album: tags.album,
            durationSeconds: Double(audio.frameCount) / audio.sampleRate)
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
        try info.save(to: SongInfo.url(in: song))
        if let artwork {
            try artwork.write(
                to: song.appending(path: CoverArt.fileName(for: artwork)), options: .atomic)
        }
        return song
    }
}
