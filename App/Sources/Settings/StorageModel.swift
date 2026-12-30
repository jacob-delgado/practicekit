import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary
import Separation

/// What the library takes on disk, song by song, and deleting a song's
/// stems or mixes; ``SongRemoval`` moves a whole song to the Trash. The
/// separation model is shown but never deleted here.
@MainActor
@Observable
final class StorageModel {
    struct Row: Identifiable, Equatable {
        let song: Song
        var storage: SongStorage
        /// The song's folder as it was read, so a deletion reaches only
        /// that one; nil for a preview's songs, which aren't on disk.
        var folder: FolderIdentity?
        var id: Song.ID { song.id }
    }

    /// A deletion waiting for the person to confirm it, saying where
    /// the song's mixes put aside go as it was asked, so deleting does
    /// what its question said (``askToDelete(_:of:)``).
    struct Deletion: Identifiable {
        /// What goes: the song's stems or its mixes.
        enum Part { case stems, mixes }
        let row: Row
        let part: Part
        /// Whether the library's disk had a Trash as the question was
        /// asked: the mixes put aside go there, or are deleted for good.
        let hasTrash: Bool
        var id: String { "\(row.id)-\(part)" }
    }

    /// Reads the songs in a library and what each takes, the files away
    /// from the main actor.
    typealias SongsReader = @MainActor (LibraryLocation) async throws -> [Row]
    /// What the installed separation model takes, or nil with none installed.
    typealias ModelSizer = @MainActor () async -> Int64?

    /// The library's songs: not read yet, read, or not readable.
    enum Reading: Equatable {
        case pending
        case read([Row])
        case failed
    }

    /// What the separation model takes: still being measured, none
    /// downloaded, or its size.
    enum ModelSize: Equatable {
        case measuring
        case notDownloaded
        case bytes(Int64)
    }

    let location: LibraryLocation
    private(set) var reading = Reading.pending
    private(set) var modelSize = ModelSize.measuring
    /// Why the last deletion didn't happen, to say so.
    private(set) var problem: String?
    /// Why the library's folder isn't there, where its songs couldn't be
    /// read for that: its drive not connected, or the folder gone.
    private(set) var whyNotThere: String?
    /// Whether the library's disk has a Trash, where mixes put aside,
    /// which Export can't make again, go as a song's mixes are deleted;
    /// without one, they're deleted for good, and the question says so.
    /// Measured before the songs show, so no question is asked of one
    /// before it is known.
    private var hasTrash = true
    var pending: Deletion?
    @ObservationIgnored private let readSongs: SongsReader
    @ObservationIgnored private let sizeModel: ModelSizer

    /// The library at `location`, its songs read by `readSongs` and the
    /// separation model measured by `sizeModel`: the disk and the journal
    /// (``songsOnDisk(knownBy:)``), unless a preview hands it figures.
    init(
        location: LibraryLocation, readSongs: @escaping SongsReader,
        sizeModel: @escaping ModelSizer = StorageModel.modelSizeOnDisk
    ) {
        self.location = location
        self.readSongs = readSongs
        self.sizeModel = sizeModel
    }

    /// The songs read; none until they are, or if they can't be.
    var rows: [Row] {
        if case .read(let rows) = reading { rows } else { [] }
    }

    var stemBytes: Int64 { rows.map(\.storage.stems).reduce(0, +) }
    var mixBytes: Int64 { rows.map(\.storage.mixes).reduce(0, +) }

    /// Reads the songs and measures them, the library's Trash first.
    func load() async {
        hasTrash = await location.hasTrash()
        do {
            reading = .read(try await readSongs(location))
            whyNotThere = nil
        } catch {
            // Said in place of the songs, with Try Again.
            whyNotThere = await location.whyNotThere()
            reading = .failed
        }
        modelSize = await sizeModel().map(ModelSize.bytes) ?? .notDownloaded
    }

    /// Asks before deleting `part` of `row`'s song, saying where its
    /// mixes put aside go as the library's disk is now.
    func askToDelete(_ part: Deletion.Part, of row: Row) {
        pending = Deletion(row: row, part: part, hasTrash: hasTrash)
    }

    /// Reads the songs in a library as `journal` knows them, each
    /// measured on disk away from the main actor: those it can open, as
    /// the window's notice names a folder it can't, and not one gone since
    /// it was listed.
    static func songsOnDisk(knownBy journal: Journal) -> SongsReader {
        { location in
            let scan = try await LibraryScanner.scanInBackground(in: location)
            return await measure(scan.songs(knowing: try journal.songs(withIDs: scan.ids)))
        }
    }

    @concurrent
    private static func measure(_ songs: [Song]) async -> [Row] {
        songs.compactMap { song in
            let folder: FolderIdentity
            do {
                folder = try FolderIdentity(of: song.folder)
            } catch {
                return nil  // Gone since it was listed: nothing of it to delete.
            }
            return Row(song: song, storage: SongStorage.measure(song), folder: folder)
        }
    }

    /// What the installed separation model takes on disk.
    static func modelSizeOnDisk() async -> Int64? {
        let store: ModelStore
        do {
            store = try ModelStore.standard()
        } catch {
            // No Application Support folder, so no model kept in it.
            return nil
        }
        guard let folder = await store.installedURL(for: .htdemucsFT) else { return nil }
        return FolderSize.bytes(in: folder)
    }

    /// Deletes what `deletion` names, the separated tracks to the Trash,
    /// then tells the windows the library changed. A song changed since
    /// the list was read (moved to the Trash, another imported under its
    /// name) is left alone, and the list read again.
    func delete(_ deletion: Deletion) {
        problem = nil
        let song = deletion.row.song
        do {
            guard let folder = deletion.row.folder else {
                throw SongStorage.DeletionFailure.songChanged
            }
            switch deletion.part {
            case .stems:
                try SongStorage.trashStems(of: song, ifStill: folder, trash: AppTrash.move)
            case .mixes:
                try SongStorage.deleteMixes(
                    of: song, ifStill: folder,
                    earlierMixes: deletion.hasTrash ? .toTheTrash(AppTrash.move) : .forGood)
            }
        } catch SongStorage.DeletionFailure.songChanged {
            problem =
                "\(song.name) changed since this list was read, so nothing was deleted. Look at "
                + "it again, then try again."
            Task { await load() }
            return
        } catch {
            problem = "\(song.name) could not be changed. Check the folder in Finder."
        }
        remeasure(deletion)
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }

    /// Measures the song `deletion` changed again.
    private func remeasure(_ deletion: Deletion) {
        guard case .read(var rows) = reading,
            let index = rows.firstIndex(where: { $0.id == deletion.row.id })
        else { return }
        rows[index].storage = SongStorage.measure(deletion.row.song)
        reading = .read(rows)
    }

    /// Moves to the library in `folder` once leaving this one has saved
    /// what it can and asked about the rest, as Quit does, since the
    /// other library's notice starts afresh and nothing failed in this
    /// one may go without a word (``QuitSaves/mayLeave(_:library:)``).
    /// Every window opens the other library once nothing is left to ask,
    /// or the person chooses it anyway.
    static func choose(_ folder: URL) async {
        let library = OpenLibrary.current()
        guard await QuitSaves.shared.mayLeave(.choosingAnotherLibrary, library: library) else {
            return
        }
        AppSettings.store.set(folder.path(percentEncoded: false), forKey: AppSettings.libraryFolder)
    }

    /// Says in the banner that the folder panel gave no folder, as it
    /// may for one it can't reach, with what to do.
    static func sayFolderNotGiven() {
        OpenLibrary.current().problems.tell(
            "The folder you chose for your library couldn't be opened. Choose it again, or "
                + "choose another.",
            showing: [])
    }

    /// Takes `song`, moved to the Trash, off the list.
    func forget(_ song: SongID) {
        guard case .read(var rows) = reading else { return }
        rows.removeAll { $0.id == song }
        reading = .read(rows)
    }
}

extension StorageModel {
    /// For previews: `songs` at sample sizes beside a downloaded separation
    /// model, read from nothing on disk.
    static func preview(songs: [Song]) -> StorageModel {
        let rows = songs.enumerated().map { index, song in
            let stems: Int64 = song.isPlayable ? Int64(140 + index * 35) * 1_000_000 : 0
            let mixes: Int64 = index.isMultiple(of: 2) ? 48_000_000 : 0
            return Row(song: song, storage: SongStorage(stems: stems, mixes: mixes))
        }
        return StorageModel(
            location: previewLocation, readSongs: { _ in rows }, sizeModel: { 318_000_000 })
    }

    /// For previews: a library folder that is there but can't be read,
    /// and no separation model downloaded yet. The folder is one every
    /// Mac has, as Settings looks on disk for one that isn't there, and
    /// would say it was gone instead.
    static func previewUnreadable() -> StorageModel {
        StorageModel(
            location: LibraryLocation(
                folder: URL(filePath: "/Library", directoryHint: .isDirectory)),
            readSongs: { _ in throw CocoaError(.fileReadNoPermission) }, sizeModel: { nil })
    }

    /// For previews: a library on a drive that isn't connected, said
    /// as the reason its songs can't be read.
    static func previewOnADriveNotConnected() -> StorageModel {
        StorageModel(
            location: LibraryLocation(folder: URL(filePath: "/Volumes/Guitar/PracticeKit")),
            readSongs: { _ in throw CocoaError(.fileReadNoSuchFile) }, sizeModel: { nil })
    }

    private static let previewLocation = LibraryLocation(folder: PreviewLibrary.folder)
}
