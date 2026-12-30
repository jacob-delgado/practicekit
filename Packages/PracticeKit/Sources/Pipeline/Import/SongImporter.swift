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
    /// journal: once the song's turn to be saved comes, as another window
    /// may be saving it, so Stop reaches an import until then.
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
/// `Songs/<id>/stems-<uuid>/`, and what was found of it, its tempo
/// included, in the journal (``ImportedSongs``). A new song is assembled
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

    /// When a song's artwork wasn't saved.
    public enum ArtworkTry: Equatable, Sendable {
        /// As the import saved its new tracks.
        case withTheTracks
        /// On Save Artwork Again, once more.
        case again
    }

    /// What couldn't be saved with a song's tracks.
    public enum Unsaved: Equatable, Sendable {
        /// That a new song is ready: its details are saved, but it isn't
        /// listed until a look at the library finds its folder, once the
        /// journal can write.
        case details
        /// The artwork of the song `of`, separated again, not saved
        /// `because`, when `tried`, which Save Artwork Again saves from
        /// the file.
        case artwork(of: SongID, because: ArtworkFailure, tried: ArtworkTry)

        /// Whether the row's command saves it: Save Artwork Again writes
        /// the artwork, unless the file has none now, but a song unlisted
        /// needs only the journal, which says what to do itself.
        public var canTryAgain: Bool {
            switch self {
            case .details: false
            case .artwork(_, let failure, _): failure.canTryAgain
            }
        }

        /// The sentence the import screen shows: what wasn't saved, and
        /// why, and what saves it: the journal, for a new song, or Save
        /// Artwork Again. Once Save Artwork Again was pressed, the row
        /// says first that the artwork still isn't saved, so a press that
        /// failed never looks as if nothing happened.
        public var explanation: String {
            switch self {
            case .details:
                // The journal couldn't save, which closes it: every
                // window shows its screen, whose Try Again opens it
                // afresh, and that first look at the library lists it.
                "The song's tracks are in, but it couldn't be added to your songs while your "
                    + "practice history can't be saved. Once Try Again opens your practice "
                    + "history, the song is added."
            case .artwork(_, let failure, .withTheTracks):
                "The new tracks are in, but its artwork wasn't saved. \(failure.whyAndWhatToDo)"
            case .artwork(_, let failure, .again):
                "Its artwork still wasn't saved. \(failure.whyAndWhatToDo)"
            }
        }
    }

    let library: LibraryLocation
    private let songs: any ImportedSongs
    private let separator: any StemSeparating
    private let launch: ImportLaunch
    private let moveItem: ImportStaging.Move
    private let trashItem: ImportStaging.Trash
    private let trashHolds: @Sendable (URL) -> Bool
    let trashFolder: @Sendable (URL) -> URL?

    /// An importer adding songs to `library`, which the journal knows as
    /// `songs`, separating them with `separator`, in `launch`, the app's
    /// run, moving its files into place with `moveItem`, and to the Trash
    /// with `trashItem`, which returns where each went; `trashHolds` says
    /// whether an item is in the Trash, and `trashFolder` where the Trash
    /// of an item's disk is.
    public init(
        library: LibraryLocation, songs: any ImportedSongs, separator: any StemSeparating,
        launch: ImportLaunch = .current,
        moveItem: @escaping @Sendable (URL, URL) async throws -> Void = {
            try FileManager.default.moveItem(at: $0, to: $1)
        },
        trashItem: @escaping @Sendable (URL) throws -> URL,
        trashHolds: @escaping @Sendable (URL) -> Bool = SongImporter.trashHolds,
        trashFolder: @escaping @Sendable (URL) -> URL? = SongImporter.trashFolder
    ) {
        self.library = library
        self.songs = songs
        self.separator = separator
        self.launch = launch
        self.moveItem = moveItem
        self.trashItem = trashItem
        self.trashHolds = trashHolds
        self.trashFolder = trashFolder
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
        let held = holding(place.song, among: known)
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
        let recording = Recording(
            seconds: Double(audio.frameCount) / audio.sampleRate, findings: findings,
            artist: tags.artist, album: tags.album, artwork: Recording.cover(of: tags.artwork))
        let placeAndSave = {
            let knownAtSave = try await LibrarySong.songs(of: self.library, known: self.songs)
            let atSave = place.atSave(of: file, seconds: seconds, among: knownAtSave)
            // Another window's import saved the file's song meanwhile:
            // held from now, and named as that import named it.
            let heldAtSave =
                atSave.song == place.song ? held : self.holding(atSave.song, among: knownAtSave)
            return try await self.save(
                stems, of: recording, at: atSave, held: heldAtSave,
                telling: SaveReports(stage: stage, stemSaved: stemSaved))
        }
        // Another window's import of the same new song saves first, for
        // this one to find it (SongSaves).
        guard case .new = place else { return try await placeAndSave() }
        return try await SongSaves.shared.oneAtATime(
            .newSong(titled: SongPlace.title(of: file), in: library), placeAndSave)
    }

    /// The library, and the song `id` among `known`, if any, held from now.
    private func holding(_ id: SongID?, among known: [LibrarySong]) -> HeldPlaces {
        let song = known.first { $0.id == id }
        return HeldPlaces(library: library.folder, song: song?.folder, title: song?.title)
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
    /// on (`held`), went as it was imported. The working folder is
    /// cleared however it went: a new song begun whose folder never moved
    /// in is forgotten then. A song's tracks are replaced in its turn
    /// (``SongSaves``), the working folder made and cleared in it too, as
    /// it may note the song's mixes put aside, which the next replacement
    /// puts aside again. `reports` is told the import is saving only once
    /// its turn comes: until then nothing of the song has changed, and
    /// Stop stops it.
    private func save(
        _ stems: [Stem: AudioSamples], of recording: Recording, at place: SongPlace,
        held: HeldPlaces, telling reports: SaveReports
    ) async throws -> SavedSong {
        try held.checkStillThere(trashHolds: trashHolds)
        switch place {
        case .new(let title):
            let staging = try beginSaving(telling: reports)
            return try await staging.cleared {
                let written = try write(
                    stems, of: SongID(), in: staging, stemSaved: reports.stemSaved)
                return try await saveNew(
                    written, titled: title, of: recording, held: held, staging: staging)
            }
        case .imported(let song), .withoutTracks(let song):
            return try await SongSaves.shared.oneAtATime(.tracks(of: song)) {
                let staging = try beginSaving(telling: reports)
                return try await staging.cleared {
                    let written = try write(
                        stems, of: song, in: staging, stemSaved: reports.stemSaved)
                    return try await replace(
                        recording.found(song, titled: held.title, stemsID: written.stemsID),
                        with: written.files, beside: recording, held: held, staging: staging)
                }
            }
        }
    }

    /// Tells `reports` the import is saving, which Stop no longer stops,
    /// unless it was stopped as it waited its turn, and returns where it
    /// saves.
    private func beginSaving(telling reports: SaveReports) throws -> ImportStaging {
        try Task.checkCancellation()
        reports.stage(.saving)
        return ImportStaging(
            in: library, songs: songs, launch: launch, move: moveItem, trash: trashItem)
    }

    /// Tracks written in an import's working folder, in the song's folder
    /// there, as a folder of their own.
    private struct WrittenStems {
        /// The song's ID.
        let song: SongID
        /// The song's folder in the working folder.
        let folder: URL
        /// The tracks' folder's ID.
        let stemsID: UUID
        /// The tracks.
        let files: StemFiles
    }

    /// Writes `stems` into `staging`'s folder for the song `id`, as new
    /// tracks, telling `stemSaved` of each.
    private func write(
        _ stems: [Stem: AudioSamples], of id: SongID, in staging: ImportStaging,
        stemSaved: (Stem) -> Void
    ) throws -> WrittenStems {
        let song = try staging.song(id)
        let stemsID = UUID()
        let stemsFolder = SongFolder.stems(stemsID, in: song)
        let gain = try StemWriter.write(stems, to: stemsFolder, written: stemSaved)
        return WrittenStems(
            song: id, folder: song, stemsID: stemsID,
            files: StemFiles(in: stemsFolder, storedGain: gain))
    }

    /// Saves a new song, `title`, its tracks `written`, assembled whole out
    /// of sight with its `recording`'s cover, begun in the journal, moved
    /// in last, and finished.
    private func saveNew(
        _ written: WrittenStems, titled title: String, of recording: Recording,
        held: HeldPlaces, staging: ImportStaging
    ) async throws -> SavedSong {
        if let artwork = recording.artwork {
            try CoverArt.save(artwork, in: written.folder)
        }
        try held.checkStillThere(trashHolds: trashHolds)
        try await songs.begin(
            recording.found(written.song, titled: title, stemsID: written.stemsID))
        let folder = try await staging.moveIn(written.folder)
        let placed = SavedSong(
            folder: folder, title: title,
            stems: StemFiles(
                in: SongFolder.stems(written.stemsID, in: folder),
                storedGain: written.files.storedGain))
        do {
            try await songs.finish(written.song)
        } catch {
            // In the library, unlisted until a scan finds its folder.
            throw Failure.tracksInWithout(.details, song: placed)
        }
        return placed
    }

    /// Moves the tracks `newStems` into the song `found` names, beside its
    /// own, and names them in the journal with what else was `found`, then
    /// saves what goes `beside` them, unless the library, or the song
    /// (`held`), went as they were written. The old tracks are deleted
    /// once the journal names the new; should it not, the new go. Once
    /// they are in, the artwork is tried, and said apart should it not be
    /// saved (``Failure/tracksInWithout(_:song:)``), as the song has
    /// changed. Run in the song's turn, no other import replacing its
    /// tracks meanwhile.
    private func replace(
        _ found: FoundSong, with newStems: StemFiles, beside recording: Recording,
        held: HeldPlaces, staging: ImportStaging
    ) async throws -> SavedSong {
        try held.checkStillThere(trashHolds: trashHolds)
        let song = SongFolder.folder(of: found.id, in: library)
        let saved = SavedSong(
            folder: song, title: held.title,
            stems: StemFiles(
                in: SongFolder.stems(found.stemsID, in: song), storedGain: newStems.storedGain))
        let replacement = try await staging.moveIn(newStems.folder, beside: song)
        do {
            try await songs.updateFound(found)
        } catch {
            await staging.undo(replacement)
            throw error
        }
        staging.keep(replacement, naming: held.title)
        guard let artwork = recording.artwork else { return saved }
        do {
            try CoverArt.save(artwork, in: song)
        } catch {
            throw Failure.tracksInWithout(
                .artwork(
                    of: found.id, because: artworkFailure(writing: error, in: song),
                    tried: .withTheTracks),
                song: saved)
        }
        return saved
    }
}

/// The kinds of file the importer reads.
extension SongImporter {
    private static let audioExtensions: Set<String> = [
        "m4a", "mp3", "wav", "flac", "aiff", "aif", "aac", "caf",
    ]

    private static let videoExtensions: Set<String> = ["mov", "mp4", "m4v"]

    /// Whether `file` is a kind of audio or video file the importer reads.
    public static func canImport(_ file: URL) -> Bool {
        let fileExtension = file.pathExtension.lowercased()
        return audioExtensions.contains(fileExtension) || videoExtensions.contains(fileExtension)
    }

    /// Whether `file` is a song protected from copying, as Apple Music's
    /// are (`.m4p`), which no Mac app can read.
    public static func isProtected(_ file: URL) -> Bool {
        file.pathExtension.lowercased() == "m4p"
    }

    /// Whether `file` is a video, whose sound is what gets imported.
    public static func isVideo(_ file: URL) -> Bool {
        videoExtensions.contains(file.pathExtension.lowercased())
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

    /// The Trash of the disk `item` is on; nil for a disk without one.
    public static let trashFolder: @Sendable (URL) -> URL? = { item in
        do {
            return try FileManager.default.url(
                for: .trashDirectory, in: .userDomainMask, appropriateFor: item, create: false)
        } catch {
            // A network disk, or another without a Trash: nothing went to one.
            return nil
        }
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

/// What an import tells as it saves: its stage, once its turn comes, and
/// each track as it is written.
private struct SaveReports {
    let stage: @Sendable (ImportStage) -> Void
    let stemSaved: @Sendable (Stem) -> Void
}

/// What an import found of a song's recording, which goes with its
/// tracks: its length, its tempo and tuning, its tags and its cover art,
/// if it has any.
private struct Recording {
    let seconds: Double
    let findings: ImportFindings
    let artist: String?
    let album: String?
    /// The cover, made again from the file's artwork, never its bytes.
    let artwork: Data?

    /// The song file's `artwork` as the song's cover, made again from its
    /// picture (``CoverArt/cover(from:)``), as a picture chosen is: a
    /// song file's artwork carries what its maker left in it, a JPEG's
    /// comments or bytes after the picture, which every mix would carry
    /// on. None where it isn't a picture, for the song to import without.
    static func cover(of artwork: Data?) -> Data? {
        guard let artwork else { return nil }
        do {
            return try CoverArt.cover(from: artwork)
        } catch {
            // Not a picture ImageIO reads whole: no cover, as with none.
            return nil
        }
    }

    /// What was found of the song `id`, titled `title`, its tracks in
    /// `stems-<stemsID>/`.
    func found(_ id: SongID, titled title: String, stemsID: UUID) -> FoundSong {
        FoundSong(
            id: id, title: title, artist: artist, album: album, recordingSeconds: seconds,
            recordingTuningSemitones: findings.tuningOffset?.value, stemsID: stemsID,
            foundTempoBPM: findings.tempoBPM)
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
