import Foundation
import UniformTypeIdentifiers

/// A song's file dropped on a window: audio or video, as the Import Songs
/// panel offers. A file opened where it is, as Finder's are, is imported
/// from there, as Import copies a song only as it imports it. One lent
/// only for the drop, as Mail lends an attachment and Voice Memos a
/// recording, is deleted as the handler it is lent to returns, before
/// Import reads it, so it is copied in that handler, into a folder of
/// this launch's own, which the app removes as it quits
/// (``removeCopies()``); one a crash left is macOS's to empty, with the
/// rest of the temporary folder.
///
/// It is read through the drop's item providers rather than
/// CoreTransferable: a `FileRepresentation`'s import closure isn't lent
/// the file for its whole run, as its documentation says, but loses it
/// a millisecond or two in, so a copy there fails on a loaded Mac and
/// the song is silently left out (macOS 27.3).
public struct DroppedSongFile: Sendable {
    /// Where the song's file is, for Import to read.
    public let url: URL

    /// What a window takes from a drop: audio or video, which Import
    /// takes; a document, a picture or a link isn't taken.
    public static let contentTypes: [UTType] = [.audio, .movie]

    /// Begins reading the songs' files a drop's `items` offer, at once, as
    /// a drop's action must: the window may read them only until it
    /// returns. An item that offers no song's file is left out.
    public static func reading(_ items: [any DroppedItem]) -> DroppedSongs {
        let songs = items.compactMap { item in songType(of: item).map { (item, $0) } }
        let (reads, arriving) = AsyncStream.makeStream(of: DroppedSongs.Arrival.self)
        if songs.isEmpty { arriving.finish() }
        for (index, (item, type)) in songs.enumerated() {
            let name = item.suggestedName
            _ = item.loadFileRepresentation(for: type, openInPlace: true) { file, isOriginal, _ in
                let read = kept(file, isOriginal: isOriginal, named: name)
                arriving.yield(DroppedSongs.Arrival(index: index, read: read))
            }
        }
        return DroppedSongs(reads: reads, songsOffered: songs.count)
    }

    /// The type of song's file `item` offers first, if any.
    private static func songType(of item: any DroppedItem) -> UTType? {
        item.registeredContentTypes.first { offered in
            contentTypes.contains { offered.conforms(to: $0) }
        }
    }

    /// Where this launch copies the files lent only for a drop, a folder
    /// of its own, so a quit removes no other copy of the app's.
    private static let copies = FileManager.default.temporaryDirectory.appending(
        path: "Dropped Songs/\(UUID().uuidString)", directoryHint: .isDirectory)

    /// The song's `file`, kept where it is when it is the original, or
    /// copied while it is lent: each copy in a folder of its own, under
    /// its name, which the import list shows. A file not given, or not
    /// copied, is named for the person to be told.
    private static func kept(
        _ file: URL?, isOriginal: Bool, named name: String?
    ) -> DroppedSongs.Read {
        guard let file else { return .notRead(name: name) }
        guard !isOriginal else { return .taken(DroppedSongFile(url: file)) }
        do {
            let folder = copies.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: file.lastPathComponent)
            try FileManager.default.copyItem(at: file, to: copy)
            return .taken(DroppedSongFile(url: copy))
        } catch {
            // Told as a sentence saying what to do, never as the error's text.
            return .notRead(name: file.lastPathComponent)
        }
    }

    /// Removes the copies this launch made of files lent for a drop, as
    /// the app quits: no import reads them after.
    public static func removeCopies() throws {
        guard FileManager.default.fileExists(atPath: copies.path) else { return }
        try FileManager.default.removeItem(at: copies)
    }
}

/// An item of a drop that offers files, as each of a drop's
/// `NSItemProvider`s does; a test lends its own file through it.
public protocol DroppedItem {
    /// The types it offers, the one its source prefers first.
    var registeredContentTypes: [UTType] { get }
    /// The name its source gives it, if any.
    var suggestedName: String? { get }
    /// Reads it as a file of `contentType`: the original, when
    /// `openInPlace` and its source allow, or else a file lent only
    /// until `completionHandler` returns, which says which it is.
    func loadFileRepresentation(
        for contentType: UTType, openInPlace: Bool,
        completionHandler: @escaping @Sendable (URL?, Bool, (any Error)?) -> Void
    ) -> Progress
}

extension NSItemProvider: DroppedItem {}

/// The songs' files one drop offered, being read since the drop began
/// reading them.
public struct DroppedSongs: Sendable {
    /// What an item gave: its song's file, or the song's name, if it has
    /// one, when it gave none or it couldn't be copied.
    fileprivate enum Read: Sendable {
        case taken(DroppedSongFile)
        case notRead(name: String?)
    }

    /// What the drop's item at `index`, among those offering a song's
    /// file, gave.
    fileprivate struct Arrival: Sendable {
        let index: Int
        let read: Read
    }

    fileprivate let reads: AsyncStream<Arrival>
    /// How many of the drop's items offer a song's file.
    fileprivate let songsOffered: Int

    /// Whether none of the drop's items offers a song's file, so the drop
    /// isn't taken.
    public var isEmpty: Bool { songsOffered == 0 }

    /// What the drop gave, once each of its songs' files is read; asked
    /// once.
    public func taken() async -> Taken {
        var arrivals: [Arrival] = []
        for await arrival in reads {
            arrivals.append(arrival)
            if arrivals.count == songsOffered { break }
        }
        var files: [DroppedSongFile] = []
        var notRead: [String?] = []
        for arrival in arrivals.sorted(by: { $0.index < $1.index }) {
            switch arrival.read {
            case .taken(let file): files.append(file)
            case .notRead(let name): notRead.append(name)
            }
        }
        return Taken(files: files, notRead: notRead)
    }

    /// What a drop gave: its songs' files, and the songs it couldn't give.
    public struct Taken: Sendable {
        /// The songs' files, for Import, in the drop's order.
        public let files: [DroppedSongFile]
        /// The songs whose files the drop couldn't give or the app
        /// couldn't copy, by name where they have one, in the drop's order.
        fileprivate let notRead: [String?]

        /// What to tell the person of the songs not read, and what to do
        /// instead; nil when every song came.
        public var sentence: String? {
            guard !notRead.isEmpty else { return nil }
            let names = notRead.map { $0.map { "“\($0)”" } ?? "a song" }.formatted(
                .list(type: .and))
            let them = notRead.count == 1 ? "it" : "them"
            return
                "\(names.prefix(1).uppercased())\(names.dropFirst()) couldn't be read from the drop. "
                + "Save \(them) to a folder first, then drop \(them) from there."
        }
    }
}
