import Foundation
import Library
import Observation
import Separation

/// What the library takes on disk, song by song, and deleting a song's
/// stems or mixes, or moving the whole song to the Trash. The separation
/// model is shown but never deleted here.
@MainActor
@Observable
final class StorageModel {
    struct Row: Identifiable, Equatable {
        let song: Song
        var storage: SongStorage
        var id: Song.ID { song.id }
    }

    /// A deletion waiting for the person to confirm it.
    struct Deletion: Identifiable {
        /// What goes: the song's stems, its mixes, or its whole folder,
        /// to the Trash.
        enum Part { case stems, mixes, song }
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
    /// it can open, as the window's notice names a folder it can't.
    nonisolated static func songsOnDisk(in location: LibraryLocation) throws -> [Row] {
        try LibraryScanner.scan(in: location).songs.map {
            Row(song: $0, storage: SongStorage.measure($0))
        }
    }

    /// What the installed separation model takes on disk.
    static func modelSizeOnDisk() async -> Int64? {
        guard let store = SeparationModel.standardStore(),
            let folder = await store.installedURL(for: .htdemucsFT)
        else { return nil }
        return FolderSize.bytes(in: folder)
    }

    /// Deletes what `deletion` names, then tells the windows the library changed.
    func delete(_ deletion: Deletion) {
        problem = nil
        let song = deletion.row.song
        do {
            switch deletion.part {
            case .stems: try SongStorage.deleteStems(of: song)
            case .mixes: try SongStorage.deleteMixes(of: song)
            case .song: try SongStorage.moveToTrash(song, in: location)
            }
        } catch SongStorage.RemovalFailure.isTheLibrary {
            problem =
                "\(song.name) is your library folder itself, so it can't be moved to the Trash. "
                + "Move its files into a folder of their own in Finder, then try again."
        } catch {
            problem = "\(song.name) could not be changed. Check the folder in Finder."
        }
        remeasure(deletion)
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }

    /// Measures the song `deletion` changed again, or takes it off the
    /// list once its folder is gone.
    private func remeasure(_ deletion: Deletion) {
        guard case .read(var rows) = reading,
            let index = rows.firstIndex(where: { $0.id == deletion.row.id })
        else { return }
        let folder = deletion.row.song.folder.path(percentEncoded: false)
        if deletion.part == .song, !FileManager.default.fileExists(atPath: folder) {
            rows.remove(at: index)
        } else {
            rows[index].storage = SongStorage.measure(deletion.row.song)
        }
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
