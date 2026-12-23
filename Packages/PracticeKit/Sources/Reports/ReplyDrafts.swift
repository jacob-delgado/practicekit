import CryptoKit
import Foundation
import Journal

/// Each report's reply as it was last sent, kept in the reviewer's library
/// by the report's identity, apart for each reviewer, so one never goes
/// on from, nor sends, another's comments: a report opened again goes on from it, so
/// every comment and mark keeps the identity it was first sent with, and
/// the reply sent again is taken in once. Beside it, the reply as written
/// since, sent or not, as a Mac app keeps a draft: the window closing or
/// the app quitting loses nothing written.
public struct ReplyDrafts: Sendable {
    /// Where the replies are kept.
    public let folder: URL
    /// Who writes the replies kept here, as they sign them.
    public let reviewer: String
    /// The folder that must be there for a reply missing from `folder`
    /// to be none: the library, which is gone with its drive unplugged,
    /// when its replies may yet be there.
    private let library: URL

    /// The replies `reviewer` writes, kept in `folder`, which is in the
    /// folder that stands for their library.
    public init(folder: URL, reviewer: String) {
        self.folder = folder
        self.reviewer = reviewer
        self.library = folder.deletingLastPathComponent()
    }

    /// The replies `reviewer` writes, kept in the library at `library`,
    /// beside its journal, in a folder of their own.
    public init(inLibrary library: URL, reviewer: String) {
        folder = library.appending(
            path: ".practicekit/replies/\(Self.folderName(of: reviewer))",
            directoryHint: .isDirectory)
        self.reviewer = reviewer
        self.library = library
    }

    /// The name of `reviewer`'s folder: their name's SHA-256 in hex, which
    /// any name, however long, can be written as in 64 characters, and
    /// which two names differing only in case, one folder on a Mac's
    /// disk, never share.
    private static func folderName(of reviewer: String) -> String {
        SHA256.hash(data: Data(reviewer.utf8)).map { String(format: "%02x", $0) }.joined()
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
    /// report goes on from it.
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
    /// can't be searched, is ``Failure/unreadable``.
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

    private func file(for report: PracticeReport, _ copy: Copy) -> URL {
        switch copy {
        case .sent: folder.appending(path: "\(report.id.uuidString).json")
        case .written: folder.appending(path: "\(report.id.uuidString).written.json")
        }
    }
}
