import Foundation
import Journal

/// Each report's reply as it was last sent, kept in the reviewer's library
/// by the report's identity: a report opened again goes on from it, so
/// every comment and mark keeps the identity it was first sent with, and
/// the reply sent again is taken in once. Beside it, the reply as written
/// since, sent or not, as a Mac app keeps a draft: the window closing or
/// the app quitting loses nothing written.
public struct ReplyDrafts: Sendable {
    /// Where the replies are kept.
    public let folder: URL
    /// The folder that must be there for a reply missing from `folder`
    /// to be none: the library, which is gone with its drive unplugged,
    /// when its replies may yet be there.
    private let library: URL

    /// The replies kept in `folder`, which is in the folder that stands
    /// for their library.
    public init(folder: URL) {
        self.folder = folder
        self.library = folder.deletingLastPathComponent()
    }

    /// The replies kept in the library at `library`, beside its journal.
    public init(inLibrary library: URL) {
        folder = library.appending(path: ".practicekit/replies", directoryHint: .isDirectory)
        self.library = library
    }

    /// Why the reply kept for a report wasn't read.
    public enum Failure: Error, Equatable {
        /// The file may be there but couldn't be read: it can't be opened,
        /// its folder can't be searched, or its library can't be seen, as
        /// with its drive unplugged. It is left as it is, to try again.
        case unreadable
        /// The file isn't a reply at all: damaged. It was set aside beside
        /// it under the name `setAside`, so the next reply kept never
        /// replaces it.
        case damaged(setAside: String)
        /// The file is a reply a newer PracticeKit kept, whose fields may
        /// mean something else here. It is left as it is, for that version
        /// to go on from, and never kept over.
        case newerVersion
    }

    /// Which of a report's replies is kept.
    public enum Copy: Sendable {
        /// The reply as last sent.
        case sent
        /// The reply as written since it was opened, sent or not.
        case written
    }

    /// The reply to `report` as last sent; a blank one when none was.
    public func draft(for report: PracticeReport) throws(Failure) -> ReplyDraft {
        try read(file(for: report, .sent)) ?? ReplyDraft()
    }

    /// The reply to `report` as last written, sent or not; nil when
    /// nothing was written since it was last opened.
    public func written(for report: PracticeReport) throws(Failure) -> ReplyDraft? {
        try read(file(for: report, .written))
    }

    /// A kept reply's file, as it reads now.
    private enum Reading {
        /// It surely isn't there: its library is, and it isn't in it.
        case absent
        /// It may be there, but it can't be read, its folder searched, or
        /// its library seen, as with its drive unplugged.
        case unreadable
        /// Its bytes.
        case read(Data)
    }

    /// The file at `file`, as it reads now: absent only when it surely
    /// isn't there, so one that can't be seen is never taken for none.
    private func reading(_ file: URL) -> Reading {
        do {
            return .read(try Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return isLibraryThere ? .absent : .unreadable
        } catch {
            return .unreadable
        }
    }

    /// Whether the library the replies are kept in is there: an unplugged
    /// drive's files are missing as if there were none.
    private var isLibraryThere: Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(
            atPath: library.path(percentEncoded: false), isDirectory: &isFolder)
            && isFolder.boolValue
    }

    /// The reply kept at `file`; nil when there is none.
    private func read(_ file: URL) throws(Failure) -> ReplyDraft? {
        let data: Data
        switch reading(file) {
        case .absent: return nil
        case .unreadable: throw .unreadable
        case .read(let bytes): data = bytes
        }
        do {
            return try FileCoding.decoder.decode(ReplyDraft.self, from: data)
        } catch {
            if Self.isNewerVersion(data) { throw .newerVersion }
            throw .damaged(setAside: try Self.setAside(file, as: "damaged"))
        }
    }

    /// The version a kept reply says it was kept by, alone.
    private struct KeptVersion: Decodable {
        let version: Int?
    }

    /// Whether `data` is a reply a newer version kept.
    private static func isNewerVersion(_ data: Data) -> Bool {
        do {
            let kept = try FileCoding.decoder.decode(KeptVersion.self, from: data)
            return (kept.version ?? 1) > ReplyDraft.currentVersion
        } catch {
            // Not a reply at all, so no version's: damaged.
            return false
        }
    }

    /// Moves the kept reply at `file` to a free name beside it, `label`
    /// added, and returns the name: "<report>.damaged.json", then
    /// "<report>.damaged 2.json". None is a kept reply's name, so no
    /// report goes on from it, but a backup carries it as it is.
    private static func setAside(_ file: URL, as label: String) throws(Failure) -> String {
        let folder = file.deletingLastPathComponent()
        let base = file.deletingPathExtension().lastPathComponent
        let name = { (number: Int) in
            number == 1 ? "\(base).\(label).json" : "\(base).\(label) \(number).json"
        }
        var number = 1
        while FileManager.default.fileExists(
            atPath: folder.appending(path: name(number)).path(percentEncoded: false))
        {
            number += 1
        }
        let free = name(number)
        do {
            try FileManager.default.moveItem(at: file, to: folder.appending(path: free))
        } catch {
            throw .unreadable
        }
        return free
    }

    /// Keeps `draft` as the reply to `report` last sent; never over one
    /// a newer version kept (``Failure/newerVersion``), nor one that can't
    /// be read (``Failure/unreadable``), which may be one.
    public func keep(_ draft: ReplyDraft, for report: PracticeReport) throws {
        try keep(draft, at: file(for: report, .sent))
    }

    /// Keeps `draft` as the reply to `report` as last written, to go on
    /// from when the report opens again; never over one a newer version
    /// kept (``Failure/newerVersion``), nor one that can't be read
    /// (``Failure/unreadable``), which may be one.
    public func keepWritten(_ draft: ReplyDraft, for report: PracticeReport) throws {
        try keep(draft, at: file(for: report, .written))
    }

    private func keep(_ draft: ReplyDraft, at file: URL) throws {
        switch reading(file) {
        case .absent: break
        case .unreadable: throw Failure.unreadable
        case .read(let kept): if Self.isNewerVersion(kept) { throw Failure.newerVersion }
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileCoding.encoder.encode(draft).write(to: file, options: .atomic)
    }

    /// Moves the `copy` kept of the reply to `report` aside, under its
    /// name with the day and time it was last changed added, so a reply
    /// kept next never replaces one that wasn't read; returns its new
    /// name, nil when there surely is none. It is read first, as it may
    /// read now though it didn't before: one a newer version kept is
    /// left as it is (``Failure/newerVersion``), for that version to go
    /// on from. One that can't be moved, nor seen, as when its folder
    /// can't be searched, is ``Failure/unreadable``. A backup carries it
    /// as it is.
    public func setAside(_ copy: Copy, of report: PracticeReport) throws(Failure) -> String? {
        let file = file(for: report, copy)
        switch reading(file) {
        case .absent: return nil
        case .unreadable: break
        case .read(let kept): if Self.isNewerVersion(kept) { throw .newerVersion }
        }
        let changed: Date
        do {
            changed =
                try file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate ?? .now
        } catch {
            // Its date unread, the time it is set aside names it.
            changed = .now
        }
        return try Self.setAside(file, as: Self.label(changed))
    }

    /// "2026-12-14 195812": a day and time a name can hold, sorting as
    /// they do.
    private static func label(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HHmmss"
        return formatter.string(from: date)
    }

    /// The reply files a backup carries, and those it couldn't read.
    public struct Carried: Sendable {
        /// Each reply kept, and each one set aside, as its file's bytes,
        /// by the file's name: a damaged one may not be text at all.
        public var files: [String: Data] = [:]
        /// The names of those that couldn't be read, left out; the
        /// folder's own name when it couldn't be opened at all.
        public var unread: [String] = []
    }

    /// Every reply kept, and every one set aside, as it is, by its file's
    /// name: what a backup carries. One that can't be read is left out
    /// and named, never failing the rest. None when nothing was ever sent;
    /// the folder named when its library can't be seen.
    public func allKept() -> Carried {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: folder.path(percentEncoded: false))
        } catch let error as CocoaError
            where error.code == .fileReadNoSuchFile && isLibraryThere
        {
            return Carried()
        } catch {
            return Carried(unread: [folder.lastPathComponent])
        }
        var carried = Carried()
        for name in names.filter(Self.isCarried).sorted() {
            do {
                carried.files[name] = try Data(contentsOf: folder.appending(path: name))
            } catch {
                carried.unread.append(name)
            }
        }
        return carried
    }

    /// Keeps each of `kept`, by file name as ``allKept()`` gave it, that
    /// isn't kept here already: one here is as new or newer. A name that
    /// isn't a report's reply, or one set aside, is passed over. Returns
    /// how many were kept.
    public func restore(_ kept: [String: Data]) throws -> Int {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var restored = 0
        for (name, contents) in kept where Self.isCarried(name) {
            let file = folder.appending(path: name)
            guard !FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
            else { continue }
            try contents.write(to: file, options: .atomic)
            restored += 1
        }
        return restored
    }

    private func file(for report: PracticeReport, _ copy: Copy) -> URL {
        switch copy {
        case .sent: folder.appending(path: "\(report.id.uuidString).json")
        case .written: folder.appending(path: "\(report.id.uuidString).written.json")
        }
    }

    /// Whether `name` is a reply's file, "<report>.json" or
    /// "<report>.written.json", or one set aside, "<report>.damaged.json",
    /// "<report>.written.2026-12-14 195812.json" or either with " 2"
    /// added: a report's identity first, so nothing else is carried and
    /// no name leaves the folder.
    private static func isCarried(_ name: String) -> Bool {
        guard
            let match = name.wholeMatch(
                of:
                    /(?<report>[^.]+)(\.written)?(\.(damaged|[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{6})( [0-9]+)?)?\.json/
            )
        else { return false }
        return UUID(uuidString: String(match.report)) != nil
    }
}
