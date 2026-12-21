import Foundation

/// Opens a tab file: MusicXML (.musicxml, .xml, or compressed .mxl) or
/// Guitar Pro 7 and 8 (.gp). Older Guitar Pro files (.gp3 to .gp5) aren't
/// read yet; they can be saved again as .gp or MusicXML.
public enum TabFile {
    /// Why a file gave no tab.
    public enum Failure: Error, Equatable {
        /// A kind of file this doesn't read.
        case unsupported(String)
        /// The file isn't what its name says, or is damaged.
        case unreadable
        /// It's a score, but none of its parts is written as tab.
        case noTab
        /// It holds far more than any song's tab.
        case tooLarge
    }

    /// The file kinds read, by extension.
    public static let extensions = ["gp", "musicxml", "xml", "mxl"]

    /// The tab parts in the file named `name` holding `data`, fretted parts
    /// first as they come in the score.
    public static func tabs(in data: Data, named name: String) throws -> [Tab] {
        do {
            return try read(data, kind: (name as NSString).pathExtension.lowercased())
        } catch let failure as Failure {
            throw failure
        } catch {
            // A damaged archive, or one that would inflate too far.
            throw Failure.unreadable
        }
    }

    private static func read(_ data: Data, kind: String) throws -> [Tab] {
        // No tab comes near this: a file this size is refused before reading.
        guard data.count <= ZipArchive.largest else { throw Failure.tooLarge }
        let tabs: [Tab]
        switch kind {
        case "gp":
            let archive = try zip(data)
            guard let score = try archive.file("Content/score.gpif"), let root = TabXML.parse(score)
            else { throw Failure.unreadable }
            tabs = try GuitarProReader.tabs(root)
        case "musicxml", "xml":
            guard let root = TabXML.parse(data) else { throw Failure.unreadable }
            tabs = try MusicXMLReader.tabs(root)
        case "mxl":
            guard let root = try compressedScore(try zip(data)) else { throw Failure.unreadable }
            tabs = try MusicXMLReader.tabs(root)
        default:
            throw Failure.unsupported(kind)
        }
        guard !tabs.isEmpty else { throw Failure.noTab }
        // Every note on a string its tuning has, whatever the file said.
        return tabs.map { $0.keepingPlayableNotes() }
    }

    private static func zip(_ data: Data) throws -> ZipArchive {
        do { return try ZipArchive(data) } catch { throw Failure.unreadable }
    }

    /// The score in a .mxl: the one its container names, or else the first
    /// MusicXML file outside META-INF.
    private static func compressedScore(_ archive: ZipArchive) throws -> TabXML? {
        if let container = try archive.file("META-INF/container.xml"),
            let path = TabXML.parse(container)?.descendant("rootfile")?.attributes["full-path"],
            let score = try archive.file(path)
        {
            return TabXML.parse(score)
        }
        let name = archive.names.first {
            !$0.hasPrefix("META-INF/") && ($0.hasSuffix(".xml") || $0.hasSuffix(".musicxml"))
        }
        return try name.flatMap { try archive.file($0) }.flatMap(TabXML.parse)
    }
}

/// A tab file opened, its parts read, before it is kept beside a song
/// (``SongTab/adopt(_:as:replacing:in:keep:)``): only a file read as a
/// tab is ever kept.
public struct OpenedTabFile: Sendable {
    /// The file's tab parts, fretted parts first as they come in the score.
    public let parts: [Tab]
    /// The file as it came.
    let data: Data
    /// Its kind, by its extension in lowercase: "gp", "musicxml".
    let kind: String

    /// The file named `name` holding `data`, opened. Throws
    /// ``TabFile/Failure`` when it isn't a tab this reads.
    public init(_ data: Data, named name: String) throws {
        parts = try TabFile.tabs(in: data, named: name)
        self.data = data
        kind = (name as NSString).pathExtension.lowercased()
    }
}
