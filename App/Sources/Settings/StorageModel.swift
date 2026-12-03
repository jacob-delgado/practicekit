import Foundation
import Library
import Observation
import Separation

/// What the library takes on disk, song by song, and deleting a song's
/// stems or mixes. The separation model is shown but never deleted here.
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
        enum Part { case stems, mixes }
        let row: Row
        let part: Part
        var id: String { "\(row.id)-\(part)" }
    }

    let location: LibraryLocation
    private(set) var rows: [Row] = []
    private(set) var modelBytes: Int64 = 0
    private(set) var problem: String?
    var pending: Deletion?

    init(location: LibraryLocation) {
        self.location = location
    }

    var stemBytes: Int64 { rows.map(\.storage.stems).reduce(0, +) }
    var mixBytes: Int64 { rows.map(\.storage.mixes).reduce(0, +) }

    /// Reads the songs and measures them away from the main actor.
    func load() async {
        let location = location
        let measured = await Task.detached {
            try? LibraryScanner.songs(in: location).map {
                Row(song: $0, storage: SongStorage.measure($0))
            }
        }.value
        if let measured {
            rows = measured
            problem = nil
        } else {
            problem = "The library folder could not be read."
        }
        if let store = try? ModelStore.standard(),
            let folder = await store.installedURL(for: .htdemucsFT)
        {
            modelBytes = FolderSize.bytes(in: folder)
        }
    }

    /// Deletes what `deletion` names, then tells the windows the library changed.
    func delete(_ deletion: Deletion) {
        do {
            switch deletion.part {
            case .stems: try SongStorage.deleteStems(of: deletion.row.song)
            case .mixes: try SongStorage.deleteMixes(of: deletion.row.song)
            }
        } catch {
            problem = "\(deletion.row.song.name) could not be changed. Check the folder in Finder."
        }
        if let index = rows.firstIndex(where: { $0.id == deletion.row.id }) {
            rows[index].storage = SongStorage.measure(deletion.row.song)
        }
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
    }
}
