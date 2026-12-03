import Foundation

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

    /// Writes empty files for the four stems with the given extension.
    func writeStems(in songPath: String, fileExtension: String) throws {
        for stem in ["drums", "bass", "other", "vocals"] {
            try write(at: "\(songPath)/stems/\(stem).\(fileExtension)")
        }
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}
