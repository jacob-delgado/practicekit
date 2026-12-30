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

    /// Copies a file lent for a drop to where it is kept: the file
    /// system's copy, or a test's.
    public typealias Copy = @Sendable (_ lent: URL, _ copy: URL) throws -> Void

    /// Begins reading the songs' files a drop's `items` offer, at once, as
    /// a drop's action must: the window may read them only until it
    /// returns. An item that offers no song's file is left out. A file
    /// lent only for the drop is kept by `copying` it.
    public static func reading(
        _ items: [any DroppedItem],
        copying copy: @escaping Copy = { try FileManager.default.copyItem(at: $0, to: $1) }
    ) -> DroppedSongs {
        let songs = items.compactMap { item in songType(of: item).map { (item, $0) } }
        let (reads, arriving) = AsyncStream.makeStream(of: DroppedSongs.Arrival.self)
        if songs.isEmpty { arriving.finish() }
        for (index, (item, type)) in songs.enumerated() {
            let name = item.suggestedName
            _ = item.loadFileRepresentation(for: type, openInPlace: true) { file, original, error in
                let read = kept(
                    file, isOriginal: original, given: error, named: name, copying: copy)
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
    /// of its own, so a quit removes no other copy of the app's; a test
    /// checks a copy is the app's own by it.
    package static let copies = FileManager.default.temporaryDirectory.appending(
        path: "Dropped Songs/\(UUID().uuidString)", directoryHint: .isDirectory)

    /// The song's `file`, kept where it is when it is the original, or
    /// copied while it is lent: each copy in a folder of its own, under
    /// its name, which the import list shows. A song whose file wasn't
    /// given, as `error` says, or not copied, is named as its source names
    /// it, else by its file's name, for the person to be told why.
    private static func kept(
        _ file: URL?, isOriginal: Bool, given error: (any Error)?, named name: String?,
        copying copy: Copy
    ) -> DroppedSongs.Read {
        guard let file else { return .notRead(DroppedSongs.NotRead(name: name, because: error)) }
        guard !isOriginal else { return .taken(DroppedSongFile(url: file)) }
        let folder = copies.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copied = folder.appending(path: file.lastPathComponent)
            try copy(file, copied)
            return .taken(DroppedSongFile(url: copied))
        } catch {
            removeFailedCopy(in: folder)
            // Told as a sentence saying what to do, never as the error's text.
            return .notRead(
                DroppedSongs.NotRead(name: name ?? file.lastPathComponent, because: error))
        }
    }

    /// Removes the `folder` of a copy that failed, and what of the copy it
    /// holds, as no import will read it.
    private static func removeFailedCopy(in folder: URL) {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            // Carrying on is right: the song is told of either way, and
            // what is left goes with the rest of the copies as the app
            // quits (removeCopies()).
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
    /// What an item gave: its song's file, or why it gave none.
    fileprivate enum Read: Sendable {
        case taken(DroppedSongFile)
        case notRead(NotRead)
    }

    /// A song whose file didn't come: by its name, if it has one, and
    /// why, which says the way on.
    fileprivate struct NotRead: Sendable {
        /// Why a song's file didn't come.
        enum Reason: Sendable {
            /// Its source didn't give it, or it couldn't be copied: saved
            /// to a folder first, it drops from there.
            case unreadable
            /// There was no room on the disk for it: with room made, it
            /// drops again.
            case noRoom
        }

        let name: String?
        let reason: Reason

        /// The song `name`, not read for the `error` its source or the
        /// copy gave, if any.
        init(name: String?, because error: (any Error)?) {
            self.name = name
            reason = error.map(Self.isNoRoom) == true ? .noRoom : .unreadable
        }

        /// Whether `error` says the disk had no room, as Foundation says
        /// it, as the system call does, or as the system call's beneath
        /// Foundation's.
        private static func isNoRoom(_ error: any Error) -> Bool {
            if let cocoa = error as? CocoaError, cocoa.code == .fileWriteOutOfSpace { return true }
            if let posix = error as? POSIXError, posix.code == .ENOSPC { return true }
            let underlying = (error as NSError).userInfo[NSUnderlyingErrorKey] as? any Error
            return underlying.map(isNoRoom) ?? false
        }
    }

    /// What the drop's item at `index`, among those offering a song's
    /// file, gave.
    fileprivate struct Arrival: Sendable {
        let index: Int
        let read: Read
    }

    /// How many of the drop's items offer a song's file.
    private let songsOffered: Int
    /// What the drop gave, gathered as each item answers, in the handler
    /// it answers in: one task, begun with the drop, as the answers come
    /// on the items' own threads, so every ask has the same answer.
    private let gathering: Task<Taken, Never>

    /// The songs whose `reads` arrive, `songsOffered` of them.
    fileprivate init(reads: AsyncStream<Arrival>, songsOffered: Int) {
        self.songsOffered = songsOffered
        gathering = Task { await Self.gather(songsOffered, from: reads) }
    }

    /// Whether none of the drop's items offers a song's file, so the drop
    /// isn't taken.
    public var isEmpty: Bool { songsOffered == 0 }

    /// What the drop gave, once each of its songs' files is read: the
    /// same however often it is asked.
    public func taken() async -> Taken {
        await gathering.value
    }

    /// What `count` items' `reads` gave, once each has answered.
    private static func gather(_ count: Int, from reads: AsyncStream<Arrival>) async -> Taken {
        var arrivals: [Arrival] = []
        for await arrival in reads {
            arrivals.append(arrival)
            if arrivals.count == count { break }
        }
        var files: [DroppedSongFile] = []
        var notRead: [NotRead] = []
        for arrival in arrivals.sorted(by: { $0.index < $1.index }) {
            switch arrival.read {
            case .taken(let file): files.append(file)
            case .notRead(let song): notRead.append(song)
            }
        }
        return Taken(files: files, notRead: notRead)
    }

    /// What a drop gave: its songs' files, and the songs it couldn't give.
    public struct Taken: Sendable {
        /// The songs' files, for Import, in the drop's order.
        public let files: [DroppedSongFile]
        /// The songs whose files the drop couldn't give or the app
        /// couldn't copy, in the drop's order.
        fileprivate let notRead: [NotRead]

        /// What to tell the person of the songs not read, and what to do
        /// instead, a sentence for each way on; nil when every song came.
        public var notice: String? {
            let unreadable = named(.unreadable).map { names, them in
                "\(names.prefix(1).uppercased())\(names.dropFirst()) couldn't be read from the "
                    + "drop. Save \(them) to a folder first, then drop \(them) from there."
            }
            let noRoom = named(.noRoom).map { names, them in
                "There isn't room on this Mac for \(names). Free up some space, then drop "
                    + "\(them) again."
            }
            let said = [unreadable, noRoom].compactMap { $0 }
            return said.isEmpty ? nil : said.joined(separator: " ")
        }

        /// The songs not read for `reason`, listed by name ("a song" for
        /// one with none), and the word for them; nil when none was.
        private func named(_ reason: NotRead.Reason) -> (names: String, them: String)? {
            let songs = notRead.filter { $0.reason == reason }
            guard !songs.isEmpty else { return nil }
            let names = songs.map { $0.name.map { "“\($0)”" } ?? "a song" }
            return (names.formatted(.list(type: .and)), songs.count == 1 ? "it" : "them")
        }
    }
}
