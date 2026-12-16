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
    /// Writing the stems into the library, and what was found into the
    /// journal.
    case saving
}

/// What analysis found of a song as it imports, in seconds, before the
/// minutes of separation: its tempo and how far it sits from A440.
public struct ImportFindings: Equatable, Sendable {
    /// The tempo found, in beats per minute; nil when none was.
    public let tempoBPM: Double?
    /// How far the recording sits from A440; positive is sharp. Nil when
    /// it couldn't be measured.
    public let tuningOffset: Semitones?

    /// Findings as given.
    public init(tempoBPM: Double?, tuningOffset: Semitones?) {
        self.tempoBPM = tempoBPM
        self.tuningOffset = tuningOffset
    }
}

/// A song an import saved into the library: its folder, and its title.
public struct SavedSong: Equatable, Sendable {
    /// The song's folder, `Songs/<id>/`.
    public let folder: URL
    /// The song's title, as the library lists it.
    public let title: String
    /// The tracks the import made, in the song's folder.
    public let stems: StemFiles

    /// A song saved as given.
    public init(folder: URL, title: String, stems: StemFiles) {
        self.folder = folder
        self.title = title
        self.stems = stems
    }
}

/// Brings one song file into the library: separated stems in
/// `Songs/<id>/stems-<uuid>/`, its tempo in `info.json`, and what else was
/// found of it in the journal (``ImportedSongs``). A new song is assembled
/// in a hidden folder and moved into place last, begun in the journal
/// before and finished after, so the library never shows a half-imported
/// song; a song's tracks made again play only once they are whole, and
/// the journal names them.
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
        case tracksInWithout(Unsaved, song: SavedSong)
    }

    /// What couldn't be saved with a song's new tracks.
    public enum Unsaved: Equatable, Sendable {
        /// What was found about it: its tempo, or, for a new song, all of
        /// it, so it isn't listed until the library is looked at again.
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
    private let songs: any ImportedSongs
    private let separator: any StemSeparating
    private let launch: ImportLaunch
    private let moveItem: ImportStaging.Move
    private let trashItem: ImportStaging.Trash
    private let trashHolds: @Sendable (URL) -> Bool

    /// An importer adding songs to `library`, which the journal knows as
    /// `songs`, separating them with `separator`, in `launch`, the app's
    /// run, moving its files into place with `moveItem`, and to the Trash
    /// with `trashItem`, which returns where each went; `trashHolds` says
    /// whether an item is in the Trash.
    public init(
        library: LibraryLocation, songs: any ImportedSongs, separator: any StemSeparating,
        launch: ImportLaunch = .current,
        moveItem: @escaping @Sendable (URL, URL) throws -> Void = {
            try FileManager.default.moveItem(at: $0, to: $1)
        },
        trashItem: @escaping @Sendable (URL) throws -> URL,
        trashHolds: @escaping @Sendable (URL) -> Bool = SongImporter.trashHolds
    ) {
        self.library = library
        self.songs = songs
        self.separator = separator
        self.launch = launch
        self.moveItem = moveItem
        self.trashItem = trashItem
        self.trashHolds = trashHolds
    }

    /// Clears away, at `now`, what imports left in the library as Quit, a
    /// crash or a power loss stopped them: this Mac's is deleted, the
    /// journal first forgetting a new song whose folder never moved in,
    /// but tracks an earlier build set aside, which go to the Trash;
    /// imports going now are left alone, so it can run while one saves.
    /// Another Mac's, and a released version's, are left a week, as one
    /// may be importing still, then put in the Trash, never deleted.
    /// Returns what it did, for the person to be told.
    @discardableResult
    public func sweepEarlierLaunches(at now: Date = .now) async -> SweptTracks {
        await ImportSweep(
            library: library, songs: songs, launch: launch, trash: trashItem, now: now
        ).run()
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
    /// imported beside it, as is a file asked after while the journal
    /// can't say.
    @MainActor
    public func songInLibrary(from file: URL) -> String? {
        let known: [LibrarySong]
        do {
            known = try LibrarySong.songs(of: library, known: songs)
        } catch {
            // The journal can't say: the import that begins asks again,
            // and fails as it can't begin the song.
            return nil
        }
        let place = SongPlace(of: file, seconds: SongPlace.seconds(of: file), among: known)
        guard case .imported(let id) = place else { return nil }
        return known.first { $0.id == id }?.title
    }

    /// Imports `file`, reporting each stage, and returns the song saved.
    /// The tempo and tuning are found first, in seconds, and reported to
    /// `found` while the minutes of separation run. Cancelling the task
    /// stops before anything is written.
    public func importSong(
        from file: URL, stage: @escaping @Sendable (ImportStage) -> Void = { _ in },
        found: @escaping @Sendable (ImportFindings) -> Void = { _ in },
        stemSaved: @escaping @Sendable (Stem) -> Void = { _ in }
    ) async throws -> SavedSong {
        let seconds = SongPlace.seconds(of: file)
        let known = try await LibrarySong.songs(of: library, known: songs)
        let place = SongPlace(of: file, seconds: seconds, among: known)
        let song = known.first { $0.id == place.song }
        let held = HeldPlaces(library: library.folder, song: song?.folder, title: song?.title)
        stage(.reading)
        let audio = try read(file)
        let tags = await SongTags.read(from: file)
        try Task.checkCancellation()
        stage(.analyzing)
        let findings = ImportFindings(
            tempoBPM: Tempo.estimate(of: audio), tuningOffset: Tuning.offset(of: audio))
        found(findings)
        try Task.checkCancellation()
        stage(.separating(0))
        let stems = try await separator.separate(audio) { stage(.separating($0)) }
        try Task.checkCancellation()
        stage(.saving)
        let recording = Recording(
            seconds: Double(audio.frameCount) / audio.sampleRate, findings: findings,
            artist: tags.artist, album: tags.album, artwork: tags.artwork)
        let atSave = place.atSave(
            of: file, seconds: seconds,
            among: try await LibrarySong.songs(of: library, known: songs))
        return try await save(stems, of: recording, at: atSave, held: held, stemSaved: stemSaved)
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

    /// Saves the song at `place`, its tracks `stems` and what was found of
    /// its `recording`, unless the library, or the song the import began
    /// on (`held`), went as it was imported. A new song is assembled whole
    /// out of sight, begun in the journal, moved in last, and finished.
    /// The working folder is cleared however it went: a new song begun
    /// whose folder never moved in is forgotten then.
    private func save(
        _ stems: [Stem: AudioSamples], of recording: Recording, at place: SongPlace,
        held: HeldPlaces, stemSaved: (Stem) -> Void
    ) async throws -> SavedSong {
        try held.checkStillThere(trashHolds: trashHolds)
        let staging = ImportStaging(
            in: library, songs: songs, launch: launch, move: moveItem, trash: trashItem)
        return try await staging.cleared {
            let id = place.song ?? SongID()
            let staged = try staging.song(id)
            let stemsID = UUID()
            let gain = try StemWriter.write(
                stems, to: SongFolder.stems(stemsID, in: staged), written: stemSaved)
            guard case .new(let title) = place else {
                let found = recording.found(id, titled: held.title, stemsID: stemsID, gain: gain)
                return try await save(
                    SongFolder.stems(stemsID, in: staged), found: found, beside: recording,
                    held: held, staging: staging)
            }
            try recording.tempo.save(to: SongInfo.url(in: staged))
            if let artwork = recording.artwork {
                try artwork.write(
                    to: staged.appending(path: CoverArt.fileName(for: artwork)), options: .atomic)
            }
            try held.checkStillThere(trashHolds: trashHolds)
            try await songs.begin(recording.found(id, titled: title, stemsID: stemsID, gain: gain))
            let folder = try staging.moveIn(staged)
            let placed = SavedSong(
                folder: folder, title: title,
                stems: StemFiles(in: SongFolder.stems(stemsID, in: folder), storedGain: gain))
            do {
                try await songs.finish(id)
            } catch {
                // In the library, unlisted until a scan finds its folder.
                throw Failure.tracksInWithout(.details, song: placed)
            }
            return placed
        }
    }

    /// Moves the tracks `newStems` into the song `found` names, beside its
    /// own, and names them in the journal with what else was `found`, then
    /// saves what goes `beside` them, unless the library, or
    /// the song (`held`), went as they were written. The old tracks are
    /// deleted once the journal names the new; should it not, the new go.
    /// Once they are in, what goes with them is each tried, and what
    /// couldn't be saved is said apart
    /// (``Failure/tracksInWithout(_:song:)``), as the song has changed.
    private func save(
        _ newStems: URL, found: FoundSong, beside recording: Recording, held: HeldPlaces,
        staging: ImportStaging
    ) async throws -> SavedSong {
        try held.checkStillThere(trashHolds: trashHolds)
        let song = SongFolder.folder(of: found.id, in: library)
        let saved = SavedSong(
            folder: song, title: held.title,
            stems: StemFiles(
                in: SongFolder.stems(found.stemsID, in: song),
                storedGain: Decibels(found.stemsGainDB)))
        let replacement = try staging.moveIn(newStems, beside: song)
        do {
            try await songs.updateFound(found)
        } catch {
            staging.undo(replacement)
            throw error
        }
        staging.keep(replacement, naming: held.title)
        let tempoSaved = Self.saved { try recording.tempo.save(to: SongInfo.url(in: song)) }
        let artworkSaved = Self.saved {
            if let artwork = recording.artwork {
                try artwork.write(
                    to: song.appending(path: CoverArt.fileName(for: artwork)), options: .atomic)
            }
        }
        switch (tempoSaved, artworkSaved) {
        case (true, true): return saved
        case (false, true): throw Failure.tracksInWithout(.details, song: saved)
        case (true, false): throw Failure.tracksInWithout(.artwork, song: saved)
        case (false, false): throw Failure.tracksInWithout(.detailsAndArtwork, song: saved)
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

/// What an import found of a song's recording, which goes with its
/// tracks: its length, its tempo and tuning, its tags and its cover art,
/// if it has any.
private struct Recording {
    let seconds: Double
    let findings: ImportFindings
    let artist: String?
    let album: String?
    let artwork: Data?

    /// The tempo found, as `info.json` keeps it: saved, it never replaces
    /// one the person confirmed.
    var tempo: SongInfo { SongInfo(tempoBPM: findings.tempoBPM) }

    /// What was found of the song `id`, titled `title`, its tracks in
    /// `stems-<stemsID>/`, stored at `gain`.
    func found(_ id: SongID, titled title: String, stemsID: UUID, gain: Decibels) -> FoundSong {
        FoundSong(
            id: id, title: title, artist: artist, album: album, recordingSeconds: seconds,
            recordingTuningSemitones: findings.tuningOffset?.value, stemsID: stemsID,
            stemsGainDB: gain.value)
    }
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

    init(library: URL, song: URL?, title: String?) {
        self.library = Self.exists(library) ? library : nil
        self.song = song.flatMap { Self.exists($0) ? $0 : nil }
        self.title = title ?? Song.untitled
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
