import Foundation
import PracticeVocabulary

/// Where a library keeps its songs, and what a song's folder holds: the
/// songs in `Songs/`, each in a folder named for its ID, holding its
/// tracks in `stems-<uuid>/`, its mixes and its artwork. What is known of
/// each is the journal's.
public enum SongFolder {
    /// The name of the library's folder of songs.
    public static let songsFolderName = "Songs"

    /// The library's folder of songs, `Songs/`.
    public static func songs(in library: LibraryLocation) -> URL {
        library.folder.appending(path: songsFolderName, directoryHint: .isDirectory)
    }

    /// The folders in `library`'s `Songs/` named for a song's ID, with the
    /// ID, in the order of their names; none before the first song. Throws
    /// when `Songs/` can't be listed.
    public static func songFolders(
        in library: LibraryLocation, fileManager: FileManager = .default
    ) throws -> [(id: SongID, folder: URL)] {
        let songs = songs(in: library)
        guard fileManager.fileExists(atPath: songs.path(percentEncoded: false)) else { return [] }
        return try fileManager.contentsOfDirectory(
            at: songs, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        )
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
        .compactMap { folder in
            guard isDirectory(folder), let id = SongID(folderName: folder.lastPathComponent)
            else { return nil }
            return (id, folder)
        }
    }

    /// Whether `url` is a folder. One gone since its folder was listed, or
    /// whose kind can't be read, is no song's.
    private static func isDirectory(_ url: URL) -> Bool {
        do {
            return try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        } catch {
            return false
        }
    }

    /// The folder of the song `id` in `library`, `Songs/<id>/`.
    public static func folder(of id: SongID, in library: LibraryLocation) -> URL {
        songs(in: library).appending(path: id.folderName, directoryHint: .isDirectory)
    }

    /// Of `songs`, the folders the Trash `trash` holds, by song: each
    /// under the name it had in `Songs/`, its song's ID, as the Trash
    /// keeps the name of what goes there. Each is looked for by that name,
    /// so the Trash is never listed. It reads the disk, so call it off
    /// the main actor.
    public static func folders(
        of songs: Set<SongID>, inTrash trash: URL, fileManager: FileManager = .default
    ) -> [SongID: SongFolderInTrash] {
        var found: [SongID: SongFolderInTrash] = [:]
        for song in songs {
            let folder = trash.appending(path: song.folderName, directoryHint: .isDirectory)
            if fileManager.fileExists(atPath: folder.path(percentEncoded: false)) {
                found[song] = SongFolderInTrash(folder: folder, movedThereAt: dateAdded(of: folder))
            }
        }
        return found
    }

    /// When `item` went into the folder it is in, as the disk keeps it:
    /// nil on one that keeps no such date.
    private static func dateAdded(of item: URL) -> Date? {
        do {
            return try item.resourceValues(forKeys: [.addedToDirectoryDateKey])
                .addedToDirectoryDate
        } catch {
            // Unread, the date is unknown, as on a disk that keeps none.
            return nil
        }
    }

    /// A folder of a song's tracks, `stems-<uuid>/`, in its folder `song`.
    public static func stems(_ id: UUID, in song: URL) -> URL {
        song.appending(path: "\(stemsPrefix)\(id.uuidString)", directoryHint: .isDirectory)
    }

    /// Whether `folder` is a folder of a song's tracks, by its name.
    public static func isStems(_ folder: URL) -> Bool {
        folder.lastPathComponent.hasPrefix(stemsPrefix)
    }

    /// The ID a folder of tracks is named for, `stems-<id>/`, spelled as
    /// ``stems(_:in:)`` spells it; nil for any other name.
    public static func stemsID(of folder: URL) -> UUID? {
        let name = folder.lastPathComponent
        guard name.hasPrefix(stemsPrefix),
            let id = UUID(uuidString: String(name.dropFirst(stemsPrefix.count))),
            name == "\(stemsPrefix)\(id.uuidString)"
        else { return nil }
        return id
    }

    /// The folders of tracks in the song folder `song`, whole or not; none
    /// when it can't be listed.
    public static func stemsFolders(in song: URL) -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(
                at: song, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ).filter(isStems)
        } catch {
            // Not a folder, gone, or not ours to list: no tracks known in it.
            return []
        }
    }

    private static let stemsPrefix = "stems-"

    /// The practice mixes Export makes, which it counts as made.
    public static func mixes(in song: URL) -> URL {
        song.appending(path: "mixes", directoryHint: .isDirectory)
    }

    /// Where mixes made from tracks since made again are put aside, on a
    /// disk without a Trash: beside the mixes, under a name of their own,
    /// so Export never counts them as made, nor reads them. The first
    /// free of "Earlier mixes", "Earlier mixes 2" and on.
    public static func earlierMixes(in song: URL) -> URL {
        var number = 1
        while true {
            let folder = song.appending(path: earlierMixes(number), directoryHint: .isDirectory)
            if !FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) {
                return folder
            }
            number += 1
        }
    }

    /// Whether `name` is one ``earlierMixes(in:)`` gives a folder:
    /// "Earlier mixes", or "Earlier mixes 2" and on, spelled as it spells
    /// them.
    public static func isEarlierMixes(_ name: String) -> Bool {
        let first = earlierMixes(1)
        guard name != first else { return true }
        guard name.hasPrefix(first + " "), let number = Int(name.dropFirst(first.count + 1))
        else { return false }
        return number >= 2 && name == earlierMixes(number)
    }

    private static func earlierMixes(_ number: Int) -> String {
        number == 1 ? "Earlier mixes" : "Earlier mixes \(number)"
    }
}
