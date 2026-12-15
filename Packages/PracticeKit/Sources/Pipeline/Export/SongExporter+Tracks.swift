import Foundation
import Library

extension SongExporter {
    /// The tracks a song's export makes its mixes from, known by the
    /// folder holding them as the file system knows it: Separate Again
    /// moves new tracks in as another folder.
    struct Tracks {
        private let folder: URL
        private let identity: FolderIdentity?

        /// The tracks `stems` are in now.
        init(_ stems: StemFiles) {
            folder = stems.url(for: .drums).deletingLastPathComponent()
            identity = Self.identity(of: folder)
        }

        /// Whether they are no longer the tracks the export began with:
        /// made again, or moved aside to be.
        var changed: Bool {
            guard let identity else { return false }
            return Self.identity(of: folder) != identity
        }

        private static func identity(of folder: URL) -> FolderIdentity? {
            do {
                return try FolderIdentity(of: folder)
            } catch {
                // Unread as the export begins, the tracks' loading says
                // why; unread since, they were moved aside.
                return nil
            }
        }
    }

    /// Why `song`'s export, which made `made` of its `total` mixes from
    /// `tracks`, failed throwing `error`: the song gone, its tracks made
    /// again, its mixes made from the earlier ones put aside, or `error`.
    func interrupted(
        _ song: Song, made: [URL], of total: Int, from tracks: Tracks, by error: any Error
    ) -> Interrupted {
        guard FileManager.default.fileExists(atPath: song.folder.path(percentEncoded: false))
        else {
            return Interrupted(done: made.count, kept: 0, total: total, cause: Failure.songGone)
        }
        guard !tracks.changed else {
            putAside(made, of: song)
            return Interrupted(done: made.count, kept: 0, total: total, cause: Failure.songChanged)
        }
        return Interrupted(done: made.count, kept: made.count, total: total, cause: error)
    }

    /// Puts `files`, made from tracks since made again, aside together
    /// beside the song's mixes (`SongFolder.earlierMixes(in:)`), so none
    /// passes for a mix of the new tracks, then in the Trash as "Earlier
    /// mixes of <song>", as import puts the song's own. A disk without a
    /// Trash keeps them aside, where Export never counts them.
    private func putAside(_ files: [URL], of song: Song) {
        let left = files.filter {
            FileManager.default.fileExists(atPath: $0.path(percentEncoded: false))
        }
        guard !left.isEmpty else { return }
        let aside = SongFolder.earlierMixes(in: song.folder)
        for file in left {
            do {
                try FileManager.default.createDirectory(
                    at: aside, withIntermediateDirectories: true)
                try FileManager.default.moveItem(
                    at: file, to: aside.appending(path: file.lastPathComponent))
            } catch {
                // Not set apart, so removed rather than kept as a mix of
                // the new tracks: this export made it moments ago, from
                // tracks Separate Again replaced.
                FileManager.default.removeWorkingItem(at: file)
            }
        }
        putInTheTrash(aside, named: "Earlier mixes of \(song.name)")
    }

    /// Puts `aside` in the Trash, named `name` there; a disk without a
    /// Trash keeps it where it is.
    private func putInTheTrash(_ aside: URL, named name: String) {
        let trashed: URL
        do {
            trashed = try trashItem(aside)
        } catch {
            // A disk without a Trash: kept aside in the song's folder.
            return
        }
        do {
            try FileManager.default.moveItem(
                at: trashed,
                to: trashed.deletingLastPathComponent().appending(
                    path: name, directoryHint: .isDirectory))
        } catch {
            // In the Trash still, under the name it went with.
        }
    }
}
