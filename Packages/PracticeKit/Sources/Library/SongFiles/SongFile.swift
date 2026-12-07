import Foundation

/// Reading a file a song keeps beside it, telling a file never saved from
/// one that can't be read or that was damaged.
public enum SongFile {
    /// Why a song's file wasn't read. Every module that keeps a file beside
    /// a song throws this one, so the app says each the same way.
    public enum Failure: Error, Equatable {
        /// The file is there but couldn't be read: its drive is gone, say.
        /// It is left as it is, to try again.
        case unreadable
        /// The file isn't what this version saves: damaged, or saved by a
        /// newer PracticeKit. It was set aside beside the song under the
        /// name `setAside`, so no save ever replaces it.
        case damaged(setAside: String)
    }

    /// The value saved in the file at `url`, or nil when none was saved.
    public static func read<Value: Decodable>(
        _ type: Value.Type, from url: URL, decoder: JSONDecoder = JSONDecoder()
    ) throws(Failure) -> Value? {
        try read(from: url) { try decoder.decode(type, from: $0) }
    }

    /// What `parse` makes of the file at `url`, or nil when none was saved.
    /// A file `parse` throws on is set aside as damaged.
    static func read<Value>(
        from url: URL, parse: (Data) throws -> Value
    ) throws(Failure) -> Value? {
        guard let data = try contents(of: url) else { return nil }
        do {
            return try parse(data)
        } catch {
            throw .damaged(setAside: try setAside(url))
        }
    }

    /// The value saved in the file at `url`, for a list of songs: nil when
    /// none was saved or it can't be read, and a damaged file is left where
    /// it is. A list shows what it can; the song's own screen reads the
    /// file with ``read(_:from:decoder:)``, setting it aside and saying so.
    public static func peek<Value: Decodable>(
        _ type: Value.Type, from url: URL, decoder: JSONDecoder = JSONDecoder()
    ) -> Value? {
        do {
            return try decoder.decode(type, from: Data(contentsOf: url))
        } catch {
            return nil
        }
    }

    /// The text saved in the file at `url`, or nil when none was saved.
    public static func readText(from url: URL) throws(Failure) -> String? {
        try read(from: url) { data in
            guard let text = String(data: data, encoding: .utf8) else {
                throw CocoaError(.fileReadInapplicableStringEncoding)
            }
            return text
        }
    }

    private static func contents(of url: URL) throws(Failure) -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch {
            throw .unreadable
        }
    }

    /// Moves the file at `url` to a free name beside it, and returns the
    /// name: "sections.damaged.json", then "sections.damaged 2.json". A
    /// folder that can't be written couldn't be read again either.
    private static func setAside(_ url: URL) throws(Failure) -> String {
        let folder = url.deletingLastPathComponent()
        let base = url.deletingPathExtension().lastPathComponent
        let suffix = url.pathExtension.isEmpty ? "" : ".\(url.pathExtension)"
        let free = (1...).lazy
            .map { $0 == 1 ? "\(base).damaged\(suffix)" : "\(base).damaged \($0)\(suffix)" }
            .first {
                !FileManager.default.fileExists(
                    atPath: folder.appending(path: $0).path(percentEncoded: false))
            }
        guard let free else { throw .unreadable }
        do {
            try FileManager.default.moveItem(at: url, to: folder.appending(path: free))
        } catch {
            throw .unreadable
        }
        return free
    }
}
