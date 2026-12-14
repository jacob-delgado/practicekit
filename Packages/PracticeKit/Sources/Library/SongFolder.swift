import Foundation

/// What a song's folder holds, and where: the layout
/// `make_practice_tracks.py` began, which the app keeps.
public enum SongFolder {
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
            let folder = song.appending(
                path: number == 1 ? "Earlier mixes" : "Earlier mixes \(number)",
                directoryHint: .isDirectory)
            if !FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) {
                return folder
            }
            number += 1
        }
    }
}
