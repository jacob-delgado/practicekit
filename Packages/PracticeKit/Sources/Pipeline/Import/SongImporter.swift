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
/// place last, so the library never shows a half-imported song, and a
/// song's tracks made again replace its own only once they are whole.
public struct SongImporter: Sendable {
    /// Why a file could not be imported.
    public enum Failure: Error, Equatable {
        /// The file is not audio the Mac can decode.
        case unreadable
        /// The file isn't there: moved, deleted, or on a disk since
        /// disconnected.
        case missing
        /// The song being separated again was moved to the Trash, or out
        /// of the library, as it was: its tracks aren't made again in a
        /// folder made anew, which would hold nothing else of the song.
        case songGone
        /// The new tracks are in `song`, but what goes with them, as
        /// `unsaved` says, couldn't be saved.
        case tracksInWithout(Unsaved, song: URL)
    }

    /// What couldn't be saved with a song's new tracks.
    public enum Unsaved: Equatable, Sendable {
        /// What was found about it: its tempo, pitch, tags and length.
        case details
        /// Its artwork.
        case artwork
        /// Both.
        case detailsAndArtwork

        /// The sentence the import screen shows: the new tracks are in,
        /// what wasn't saved, and the row's command (`again`) to try once
        /// more.
        public func explanation(naming again: ImportQueue.Again) -> String {
            let what =
                switch self {
                case .details: "its tempo and pitch weren't"
                case .artwork: "its artwork wasn't"
                case .detailsAndArtwork: "its tempo, pitch and artwork weren't"
                }
            return
                "The new tracks are in, but \(what) saved. Choose \(again.name) to try once more."
        }
    }

    private static let audioExtensions: Set<String> = [
        "m4a", "mp3", "wav", "flac", "aiff", "aif", "aac", "caf",
    ]

    private let library: LibraryLocation
    private let separator: any StemSeparating
    private let launch: ImportLaunch
    private let moveItem: ImportStaging.Move
    private let trashItem: ImportStaging.Trash

    /// An importer adding songs to `library`, separating them with
    /// `separator`, in `launch`, the app's run, moving its files into place
    /// with `moveItem`, and to the Trash with `trashItem`, which returns
    /// where each went.
    public init(
        library: LibraryLocation, separator: any StemSeparating, launch: ImportLaunch = .current,
        moveItem: @escaping @Sendable (URL, URL) throws -> Void = {
            try FileManager.default.moveItem(at: $0, to: $1)
        },
        trashItem: @escaping @Sendable (URL) throws -> URL = { item in
            var trashed: NSURL?
            try FileManager.default.trashItem(at: item, resultingItemURL: &trashed)
            return (trashed as URL?) ?? item
        }
    ) {
        self.library = library
        self.separator = separator
        self.launch = launch
        self.moveItem = moveItem
        self.trashItem = trashItem
    }

    /// Clears away, at `now`, what imports left in the library as Quit, a
    /// crash or a power loss stopped them, or as their tracks couldn't be
    /// put back: tracks being replaced go back to their song, or to the
    /// Trash when it can't be found. The rest of this Mac's is deleted;
    /// imports going now are left alone, so it can run while one saves.
    /// Another Mac's, and a released version's, are left a week, as one
    /// may be importing still, then put back or put in the Trash, never
    /// deleted. Returns what it did, for the person to be told.
    @discardableResult
    public func sweepEarlierLaunches(at now: Date = .now) -> SweptTracks {
        ImportSweep(library: library, launch: launch, trash: trashItem, now: now).run()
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
        /// Its folder, holding the song already, or one that may be: the
        /// queue leaves it be, and Import Again asks before redoing it.
        case imported(URL)
        /// A folder to import into: new, empty, or the song's own whose
        /// tracks were deleted, known by the length it keeps.
        case free(URL)

        var folder: URL {
            switch self {
            case .imported(let folder), .free(let folder): folder
            }
        }
    }

    /// What a folder of a file's name holds, for that file.
    private enum Held {
        /// Nothing: a folder to import into.
        case nothing
        /// The file's song, as long.
        case theSong
        /// The file's song by the length it keeps, its tracks deleted:
        /// imported into again without asking.
        case theSongWithoutTracks
        /// A song that can't be told from the file's, from before lengths
        /// were kept: asked about, unless a later folder is the song.
        case maybeTheSong
        /// Another song of the name, or a folder of songs.
        case another
    }

    /// Whether two lengths are one song's.
    private enum Likeness {
        case same, different, unknown
    }

    /// Songs this much apart in length are different songs of one name.
    private static let sameLengthSeconds = 0.5

    /// Where the song from `file` goes: the folder named for the file, as
    /// the script named it, unless another song of the name is there, then
    /// "Name 2", "Name 3" and on. A song that may be the file's is it only
    /// when no later folder of the name certainly is.
    private func place(for file: URL) -> Place {
        let name = file.deletingPathExtension().lastPathComponent
        let seconds = Self.seconds(of: file)
        var maybe: URL?
        var number = 1
        while true {
            let folder = library.folder.appending(
                path: number == 1 ? name : "\(name) \(number)", directoryHint: .isDirectory)
            switch Self.held(in: folder, forFileOf: seconds) {
            case .nothing: return maybe.map(Place.imported) ?? .free(folder)
            case .theSong: return .imported(folder)
            case .theSongWithoutTracks: return .free(folder)
            case .maybeTheSong:
                maybe = maybe ?? folder
                number += 1
            case .another: number += 1
            }
        }
    }

    /// Where the song from `file` goes as its import ends: `place`, as
    /// the import began, unless that folder was free then and another
    /// window's import has since saved a different song there; then the
    /// next free one. A folder that can't be read for a moment never
    /// moves it.
    private func placeAtSave(_ place: Place, for file: URL) -> URL {
        guard case .free(let folder) = place, LibraryScanner.isSong(folder),
            Self.held(in: folder, forFileOf: Self.seconds(of: file)) == .another
        else { return place.folder }
        return self.place(for: file).folder
    }

    /// What `folder` holds for a file `seconds` long. A song is the file's
    /// when it is as long, by its tracks or, those deleted or damaged, by
    /// the length its info keeps. One that can't be told either way, from
    /// before that was kept, may be. A file that can't be measured is no
    /// song's, and a folder of songs is never one.
    private static func held(in folder: URL, forFileOf seconds: Double?) -> Held {
        guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else {
            return .nothing
        }
        guard LibraryScanner.isSong(folder) else { return isEmpty(folder) ? .nothing : .another }
        let kept = SongInfo.load(from: SongInfo.url(in: folder)).durationSeconds
        guard let stems = StemFiles.find(in: folder.appending(path: "stems")) else {
            switch likeness(of: kept, to: seconds) {
            case .same: return .theSongWithoutTracks
            case .unknown: return .maybeTheSong
            case .different: return .another
            }
        }
        let held = Self.seconds(of: stems.url(for: .drums)) ?? kept
        switch likeness(of: held, to: seconds) {
        case .same: return .theSong
        case .unknown: return .maybeTheSong
        case .different: return .another
        }
    }

    /// Whether `held`, a song's length, is a file `seconds` long's.
    private static func likeness(of held: Double?, to seconds: Double?) -> Likeness {
        guard let seconds else { return .different }
        guard let held else { return .unknown }
        return abs(held - seconds) < sameLengthSeconds ? .same : .different
    }

    /// Whether `folder` holds nothing that shows in Finder.
    private static func isEmpty(_ folder: URL) -> Bool {
        do {
            return try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ).isEmpty
        } catch {
            // A folder that can't be listed may hold songs: never import
            // into it.
            return false
        }
    }

    /// The folder a song from `file` lives in (``songInLibrary(from:)``):
    /// named for the file, or numbered beside another song of its name.
    public func destination(for file: URL) -> URL {
        place(for: file).folder
    }

    /// The song from `file` the library already has, named as the library
    /// lists it ("Harbor Road 2"), so importing it again would only repeat
    /// the work, or repair tracks that can't be read: a song of its name,
    /// as long, or one that can't be told apart from it. Nil when it has
    /// none; another song of the name is imported beside it.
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
        let place = place(for: file)
        // A song separated again, or whose tracks were deleted: gone by the
        // save, it was moved to the Trash meanwhile.
        let hadSong = Self.exists(place.folder)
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
        guard !hadSong || Self.exists(place.folder) else { throw Failure.songGone }
        return try save(
            stems, info: info, artwork: tags.artwork, in: placeAtSave(place, for: file),
            stemSaved: stemSaved)
    }

    private static func exists(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.path(percentEncoded: false))
    }

    private func read(_ file: URL) throws -> AudioSamples {
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
            throw Failure.missing
        }
        do {
            return try AudioFile.load(file)
        } catch {
            throw Failure.unreadable
        }
    }

    /// Saves the song into `song`. Once its new tracks are in, what goes
    /// with them is each tried, and what couldn't be saved is said apart
    /// (``Failure/tracksInWithout(_:)``), as the song has changed.
    private func save(
        _ stems: [Stem: AudioSamples], info: SongInfo, artwork: Data?, in song: URL,
        stemSaved: (Stem) -> Void
    ) throws -> URL {
        let staging = ImportStaging(in: library, launch: launch, move: moveItem, trash: trashItem)
        defer { staging.clear() }
        try StemWriter.write(stems, to: staging.newStems, written: stemSaved)
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        try staging.moveStems(into: song)
        let detailsSaved = Self.saved { try info.save(to: SongInfo.url(in: song)) }
        let artworkSaved = Self.saved {
            if let artwork {
                try artwork.write(
                    to: song.appending(path: CoverArt.fileName(for: artwork)), options: .atomic)
            }
        }
        switch (detailsSaved, artworkSaved) {
        case (true, true): return song
        case (false, true): throw Failure.tracksInWithout(.details, song: song)
        case (true, false): throw Failure.tracksInWithout(.artwork, song: song)
        case (false, false): throw Failure.tracksInWithout(.detailsAndArtwork, song: song)
        }
    }

    /// Whether `save` saved: its error is said as what wasn't saved.
    private static func saved(_ save: () throws -> Void) -> Bool {
        do {
            try save()
            return true
        } catch {
            // Said as what the new tracks are in without.
            return false
        }
    }
}
