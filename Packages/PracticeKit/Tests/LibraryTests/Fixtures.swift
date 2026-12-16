import Foundation
import PracticeVocabulary

/// A throwaway folder for one test, removed when the test's `defer` runs.
struct TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "LibraryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// Writes `contents` at a path relative to the folder, creating parents.
    @discardableResult
    func write(_ contents: String = "", at relativePath: String) throws -> URL {
        let file = url.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
        return file
    }

    /// Writes empty files for the four stems with the given extension in
    /// the folder at `stemsPath`.
    func writeStems(in stemsPath: String, fileExtension: String) throws {
        for stem in ["drums", "bass", "other", "vocals"] {
            try write(at: "\(stemsPath)/\(stem).\(fileExtension)")
        }
    }

    /// A song's folder in the library, `Songs/<id>`, relative to the folder.
    func songPath(_ id: SongID) -> String {
        "Songs/\(id.folderName)"
    }

    /// Writes a song as the library keeps it: `Songs/<id>/`, with its four
    /// stems (empty FLAC files) in a `stems-<uuid>` folder unless `stems`
    /// is false, and an `info.json` holding `title` when one is given.
    @discardableResult
    func writeSong(
        _ id: SongID = SongID(), title: String? = nil, stems: Bool = true
    ) throws
        -> SongID
    {
        try FileManager.default.createDirectory(
            at: url.appending(path: songPath(id)), withIntermediateDirectories: true)
        if stems {
            try writeStems(in: "\(songPath(id))/stems-\(UUID().uuidString)", fileExtension: "flac")
        }
        if let title {
            try write(#"{"title": "\#(title)"}"#, at: "\(songPath(id))/info.json")
        }
        return id
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
