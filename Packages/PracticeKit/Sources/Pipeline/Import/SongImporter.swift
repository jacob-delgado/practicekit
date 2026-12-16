import AVFoundation
import Analysis
import Audio
import Foundation
import Library
import PracticeVocabulary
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
    /// Finding the tempo and tuning, known in seconds, before the
    /// instruments take minutes to separate.
    case analyzing
    /// Separating the instruments; the fraction done, 0 to 1.
    case separating(Double)
    /// Writing the stems and info into the library.
    case saving
}

/// Brings one song file into the library: separated stems in
/// `Songs/<id>/stems-<uuid>/`, and its title, tempo and tuning in
/// `info.json`. A new song is assembled in a hidden folder and moved into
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
        /// The library couldn't be reached to save the song: its disk
        /// disconnected, most likely.
        case libraryGone
        /// The song whose tracks were being made again was moved to the
        /// Trash meanwhile: they aren't saved in a folder made anew, which
        /// would hold nothing else of the song.
        case songInTheTrash
        /// The song titled as the string, whose tracks were being made
        /// again, left the library meanwhile, though not for the Trash:
        /// moved to `now`, or deleted (nil). Nothing is saved in its place.
        case songGone(String, now: URL?)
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
    private let trashHolds: @Sendable (URL) -> Bool

    /// An importer adding songs to `library`, separating them with
    /// `separator`, in `launch`, the app's run, moving its files into place
    /// with `moveItem`, and to the Trash with `trashItem`, which returns
    /// where each went; `trashHolds` says whether an item is in the Trash.
    public init(
        library: LibraryLocation, separator: any StemSeparating, launch: ImportLaunch = .current,
        moveItem: @escaping @Sendable (URL, URL) throws -> Void = {
            try FileManager.default.moveItem(at: $0, to: $1)
        },
        trashItem: @escaping @Sendable (URL) throws -> URL,
        trashHolds: @escaping @Sendable (URL) -> Bool = SongImporter.trashHolds
    ) {
        self.library = library
        self.separator = separator
        self.launch = launch
        self.moveItem = moveItem
        self.trashItem = trashItem
        self.trashHolds = trashHolds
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
        guard let seconds = SongPlace.seconds(of: file) else { return nil }
        let uncompressed = seconds * 44_100 * 2 * 3 * Double(Stem.allCases.count)
        return Int64((uncompressed * 0.6).rounded())
    }

    /// The song from `file` the library already has, by its title as the
    /// library lists it ("Harbor Road 2"), so importing it again would only
    /// repeat the work, or repair tracks that can't be read: a song of its
    /// title, as long. Nil when it has none; another song of the title is
    /// imported beside it.
    public func songInLibrary(from file: URL) -> String? {
        guard case .imported(let id) = SongPlace(of: file, in: library) else { return nil }
        let folder = SongFolder.folder(of: id, in: library)
        return SongInfo.load(from: SongInfo.url(in: folder)).title ?? SongPlace.title(of: file)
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
        let place = SongPlace(of: file, in: library)
        let held = HeldPlaces(
            library: library.folder, song: place.song.map { SongFolder.folder(of: $0, in: library) }
        )
        stage(.reading)
        let audio = try read(file)
        let tags = await SongTags.read(from: file)
        try Task.checkCancellation()
        stage(.analyzing)
        let info = SongInfo(
            tempoBPM: Tempo.estimate(of: audio), tuningOffset: Tuning.offset(of: audio),
            title: SongPlace.title(of: file), artist: tags.artist, album: tags.album,
            durationSeconds: Double(audio.frameCount) / audio.sampleRate)
        found(info)
        try Task.checkCancellation()
        stage(.separating(0))
        let stems = try await separator.separate(audio) { stage(.separating($0)) }
        try Task.checkCancellation()
        stage(.saving)
        return try save(
            stems, beside: BesideTracks(info: info, artwork: tags.artwork),
            at: place.atSave(of: file, in: library), held: held, stemSaved: stemSaved)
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

    /// Saves the song at `place`, its tracks `stems` and what goes `beside`
    /// them, unless the library, or the song the import began on (`held`),
    /// went as it was imported. A new song is assembled whole out of sight
    /// and moved in last.
    private func save(
        _ stems: [Stem: AudioSamples], beside: BesideTracks, at place: SongPlace, held: HeldPlaces,
        stemSaved: (Stem) -> Void
    ) throws -> URL {
        try held.checkStillThere(trashHolds: trashHolds)
        let staging = ImportStaging(in: library, launch: launch, move: moveItem, trash: trashItem)
        defer { staging.clear() }
        let id = place.song ?? SongID()
        let staged = try staging.song(id)
        let newStems = SongFolder.stems(UUID(), in: staged)
        try StemWriter.write(stems, to: newStems, written: stemSaved)
        guard case .new(let title) = place else {
            return try save(
                newStems, beside: beside, into: SongFolder.folder(of: id, in: library), held: held,
                staging: staging)
        }
        try Self.info(beside.info, titled: title).save(to: SongInfo.url(in: staged))
        if let artwork = beside.artwork {
            try artwork.write(
                to: staged.appending(path: CoverArt.fileName(for: artwork)), options: .atomic)
        }
        try held.checkStillThere(trashHolds: trashHolds)
        return try staging.moveIn(staged)
    }

    /// `info` titled `title`; with none, a save keeps the title saved.
    private static func info(_ info: SongInfo, titled title: String?) -> SongInfo {
        SongInfo(
            tempoBPM: info.tempoBPM, tuningOffset: info.tuningOffset, title: title,
            artist: info.artist, album: info.album, durationSeconds: info.durationSeconds)
    }

    /// Moves the tracks `newStems` into the song in its folder `song`, then
    /// what goes `beside` them, its title kept as it is, unless the
    /// library, or the song (`held`), went as they were written. Once its
    /// new tracks are in, what goes with them is each tried, and what
    /// couldn't be saved is said apart (``Failure/tracksInWithout(_:song:)``),
    /// as the song has changed.
    private func save(
        _ newStems: URL, beside: BesideTracks, into song: URL, held: HeldPlaces,
        staging: ImportStaging
    ) throws -> URL {
        try held.checkStillThere(trashHolds: trashHolds)
        try staging.moveStems(newStems, into: song)
        let kept = Self.info(beside.info, titled: nil)
        let detailsSaved = Self.saved { try kept.save(to: SongInfo.url(in: song)) }
        let artworkSaved = Self.saved {
            if let artwork = beside.artwork {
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

extension SongImporter {
    /// Moves an item to the Trash of its disk, as Finder does, and
    /// returns where it went: the app's importers' Trash. Asked for, never
    /// a default, so an importer under test can't reach the Mac's.
    public static let systemTrash: @Sendable (URL) throws -> URL = { item in
        var trashed: NSURL?
        try FileManager.default.trashItem(at: item, resultingItemURL: &trashed)
        return (trashed as URL?) ?? item
    }

    /// Whether `item` is in the Trash of its disk.
    public static let trashHolds: @Sendable (URL) -> Bool = { item in
        var relationship = FileManager.URLRelationship.other
        do {
            try FileManager.default.getRelationship(
                &relationship, of: .trashDirectory, in: .userDomainMask, toItemAt: item)
        } catch {
            // A disk without a Trash, or the item gone again: not in one.
            return false
        }
        return relationship == .contains
    }
}

/// What is saved beside a song's tracks once they are in: its details,
/// and its cover art, if it has any.
private struct BesideTracks {
    let info: SongInfo
    let artwork: Data?
}

/// The library, and the song, an import began on, held to say where
/// either went should it go before the import saves.
private struct HeldPlaces {
    /// The library's folder; nil when the import began before it was
    /// made, as a first import makes it.
    let library: URL?
    /// The song's folder; nil when the import began on no song.
    let song: URL?
    /// The song's title, as it was when the import began.
    let title: String
    /// Finds the song's folder wherever it is moved on its disk; nil when
    /// it couldn't be made.
    private let songBookmark: Data?

    init(library: URL, song: URL?) {
        self.library = Self.exists(library) ? library : nil
        self.song = song.flatMap { Self.exists($0) ? $0 : nil }
        title = song.flatMap { SongInfo.load(from: SongInfo.url(in: $0)).title } ?? Song.untitled
        guard let song = self.song else {
            songBookmark = nil
            return
        }
        do {
            songBookmark = try song.bookmarkData()
        } catch {
            // Where it goes can't be followed: should it go, it is said
            // to be gone.
            songBookmark = nil
        }
    }

    /// Throws unless the library and the song are still there: the
    /// library gone, as its disk is disconnected; or the song gone, to the
    /// Trash, as `trashHolds` says, or elsewhere, so a folder made for it
    /// would hold nothing else of it.
    func checkStillThere(trashHolds: (URL) -> Bool) throws {
        if let library, !Self.exists(library) { throw SongImporter.Failure.libraryGone }
        guard let song, !Self.exists(song) else { return }
        let now = songNow
        if let now, trashHolds(now) { throw SongImporter.Failure.songInTheTrash }
        throw SongImporter.Failure.songGone(title, now: now)
    }

    /// Where the song's folder is now; nil when it can't be found.
    private var songNow: URL? {
        guard let songBookmark else { return nil }
        var isStale = false
        do {
            return try URL(
                resolvingBookmarkData: songBookmark, options: [.withoutUI, .withoutMounting],
                bookmarkDataIsStale: &isStale)
        } catch {
            // Deleted, or on a disk not connected: nowhere to be found.
            return nil
        }
    }

    private static func exists(_ item: URL) -> Bool {
        FileManager.default.fileExists(atPath: item.path(percentEncoded: false))
    }
}
