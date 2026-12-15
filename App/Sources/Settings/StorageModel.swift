import Foundation
import Library
import Observation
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

    /// A deletion waiting for the person to confirm it.
    struct Deletion: Identifiable {
        /// What goes: the song's stems or its mixes.
        enum Part { case stems, mixes }
        let row: Row
        let part: Part
        var id: String { "\(row.id)-\(part)" }
    }

    /// Reads the songs in a library and what each takes, away from the
    /// main actor.
    typealias SongsReader = @Sendable (LibraryLocation) throws -> [Row]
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
    var pending: Deletion?
    @ObservationIgnored private let readSongs: SongsReader
    @ObservationIgnored private let sizeModel: ModelSizer

    /// The library at `location`, its songs read by `readSongs` and the
    /// separation model measured by `sizeModel`: the disk, unless a preview
    /// hands it figures.
    init(
        location: LibraryLocation, readSongs: @escaping SongsReader = StorageModel.songsOnDisk,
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

    /// Reads the songs and measures them away from the main actor.
    func load() async {
        let (location, readSongs) = (location, readSongs)
        do {
            reading = .read(try await Task.detached { try readSongs(location) }.value)
        } catch {
            // Said in place of the songs, with Try Again.
            reading = .failed
        }
        modelSize = await sizeModel().map(ModelSize.bytes) ?? .notDownloaded
    }

    /// The songs in the library at `location`, each measured on disk: those
    /// it can open, as the window's notice names a folder it can't, and
    /// not one gone since it was listed.
    nonisolated static func songsOnDisk(in location: LibraryLocation) throws -> [Row] {
        try LibraryScanner.scan(in: location).songs.compactMap { song in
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
                try SongStorage.trashStems(of: song, ifStill: folder, trash: SongRemoval.trash)
            case .mixes: try SongStorage.deleteMixes(of: song, ifStill: folder)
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

    /// Moves to the library in `folder` in Quit's two steps, as the other
    /// library's notice starts afresh and nothing failed in this one may
    /// go without a word (``QuitSaves``). It saves what waits and tries
    /// failed saves again, then asks about those that still fail and about
    /// the session or take the switch would end; then it ends and saves
    /// those, and asks again about what that lost. Every window opens the
    /// other library once nothing is left to ask, or the person chooses it
    /// anyway.
    func choose(_ folder: URL) async {
        let saves = QuitSaves.shared
        saves.saveWhatWaits()
        guard await mayChoose(hasEnded: false) else { return }
        saves.endWhatQuittingEnds()
        guard await mayChoose(hasEnded: true) else { return }
        AppSettings.store.set(folder.path(percentEncoded: false), forKey: AppSettings.libraryFolder)
    }

    /// Asks what the switch would end and lose, `hasEnded` what it ends or
    /// not, until nothing is left to ask or the person answers; returns
    /// whether to choose the other library.
    private func mayChoose(hasEnded: Bool) async -> Bool {
        while true {
            let question = await switchQuestion(hasEnded: hasEnded)
            guard !question.isEmpty else { return true }
            switch question.ask() {
            case .tryAgain: continue
            case .choose: return true
            case .stay: return false
            }
        }
    }

    /// Waits a while for takes being saved, then tries every failed save
    /// again once the library's drive answers, as Quit does: a save tried
    /// on a drive that hangs would hang the app. Returns what the switch
    /// would still lose, and what it would end, `hasEnded` it or not.
    private func switchQuestion(hasEnded: Bool) async -> LibrarySwitchQuestion {
        let takesSaved = await QuitSaves.shared.takesSaved()
        let library = OpenLibrary.current()
        let problems = library.problems
        if problems.wouldLoseSaves, await LibraryDrive.answers(at: library.location.folder) {
            _ = problems.saveBeforeLeaving()
        }
        return LibrarySwitchQuestion(
            notSaved: problems.lost(by: .choosingAnotherLibrary),
            keptUntilLeft: problems.keptUntilLeft(by: .choosingAnotherLibrary),
            goingOn: hasEnded ? [] : QuitSaves.shared.goingOn, isSavingATake: !takesSaved,
            hasEnded: hasEnded)
    }

    /// Takes `song`, moved to the Trash, off the list.
    func forget(_ song: Song) {
        guard case .read(var rows) = reading else { return }
        rows.removeAll { $0.id == song.id }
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

    /// For previews: a library folder that can't be read, and no
    /// separation model downloaded yet.
    static func previewUnreadable() -> StorageModel {
        StorageModel(
            location: previewLocation,
            readSongs: { _ in throw CocoaError(.fileReadNoPermission) }, sizeModel: { nil })
    }

    private static let previewLocation = LibraryLocation(folder: PreviewLibrary.folder)
}
