import Foundation
import PracticeVocabulary

/// A song's tab file, kept beside the song as it came, named for the
/// tab's identity, `tab-<id>.<ext>`, while the journal keeps which tab is
/// the song's and how it lies over the recording (``AdoptedTab``). A new
/// tab's file never shares the old one's name, so each write of the two
/// can be undone.
public enum SongTab {
    /// The parts of `tab`'s file beside the song in `songFolder`. Throws
    /// when the file is gone, or can't be read as a tab.
    public static func parts(of tab: AdoptedTab, in songFolder: URL) throws -> [Tab] {
        guard let file = file(of: tab, in: songFolder) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        return try TabFile.tabs(in: Data(contentsOf: file), named: file.lastPathComponent)
    }

    /// Adopts `opened` as the song's tab, `tab`, in place of `replaced`:
    /// writes its file, has the journal name it with `keep`, and only then
    /// deletes `replaced`'s file. Should `keep` throw, the new file is
    /// deleted and the old tab stays as it was.
    public static func adopt(
        _ opened: OpenedTabFile, as tab: AdoptedTab, replacing replaced: AdoptedTab?,
        in songFolder: URL, keep: () throws -> Void
    ) throws {
        let file = songFolder.appending(path: fileName(of: tab, kind: opened.kind))
        try opened.data.write(to: file, options: .atomic)
        do {
            try keep()
        } catch {
            deleteUnnamed(file)
            throw error
        }
        if let replaced, let old = Self.file(of: replaced, in: songFolder) { deleteUnnamed(old) }
    }

    /// Where a removed tab's file went, for Undo to put it back from.
    public enum Removal: Equatable, Sendable {
        /// None was beside the song.
        case noFile
        /// Moved to the Trash, to this place there.
        case trashed(URL)
        /// Kept beside the song, as the Trash wouldn't take it (on a drive
        /// without one), under a name Add Again doesn't read as a tab:
        /// "Removed tab-<id>.gp".
        case setAside(URL)

        /// Where the file is now; nil with none.
        public var file: URL? {
            switch self {
            case .noFile: nil
            case .trashed(let file), .setAside(let file): file
            }
        }
    }

    /// Removes the song's tab, `tab`: sets its file aside, has the journal
    /// forget it with `forget`, and only then moves the file to the Trash
    /// with `trash`, for Undo to put it back
    /// (``putBack(_:from:in:keep:)``). Set aside first, no file the
    /// journal forgot is ever left where Add Again would bring the tab
    /// back. Throws, changing nothing, when the file can't be set aside or
    /// `forget` throws.
    public static func remove(
        _ tab: AdoptedTab, from songFolder: URL, trash: (URL) throws -> URL,
        forget: () throws -> Void
    ) throws -> Removal {
        guard let file = file(of: tab, in: songFolder) else {
            try forget()
            return .noFile
        }
        let files = FileManager.default
        let setAside = songFolder.appending(path: setAsidePrefix + file.lastPathComponent)
        try files.moveItem(at: file, to: setAside)
        do {
            try forget()
        } catch {
            do {
                try files.moveItem(at: setAside, to: file)
            } catch {
                // Left set aside, the tab still named: the player says it
                // can't read it, with Import Tab Again.
            }
            throw error
        }
        do {
            return .trashed(try trash(setAside))
        } catch {
            // Refused, as on a drive without a Trash: kept where it is,
            // which the player says, and Undo puts it back from there.
            return .setAside(setAside)
        }
    }

    /// What a removed tab's file kept beside the song is named before its
    /// own name, so Add Again doesn't read it as a tab.
    private static let setAsidePrefix = "Removed "

    /// Whether a removed tab came back.
    public enum PutBack: Equatable, Sendable {
        /// Back beside the song, and named by the journal again.
        case putBack
        /// Not back, nor named again: its file left the Trash, or where
        /// it was set aside, since it was removed.
        case fileGone
    }

    /// Puts back `tab`, removed: moves its file back beside the song in
    /// `songFolder` from where `removal` left it, then has the journal
    /// name it again with `keep`. Should `keep` throw, the file goes back
    /// there. A tab removed without a file is named again as it was. One
    /// whose file has gone since, the Trash emptied, isn't: Undo can't
    /// bring it back.
    public static func putBack(
        _ tab: AdoptedTab, from removal: Removal, in songFolder: URL, keep: () throws -> Void
    ) throws -> PutBack {
        let files = FileManager.default
        guard let moved = removal.file else {
            try keep()
            return .putBack
        }
        guard files.fileExists(atPath: moved.path(percentEncoded: false)) else { return .fileGone }
        let file = songFolder.appending(path: fileName(of: tab, kind: moved.pathExtension))
        try files.moveItem(at: moved, to: file)
        do {
            try keep()
        } catch {
            do {
                try files.moveItem(at: file, to: moved)
            } catch {
                // Left beside the song, unnamed: a stray, as a file
                // deleteUnnamed couldn't delete is.
            }
            throw error
        }
        return .putBack
    }

    /// The tab of a song whose journal record is gone, as Add Again finds
    /// it: the one tab file beside the song in `songFolder`, named for its
    /// identity, at the song's start and one beat to each quarter note.
    /// Nil with none, or with two or more, which can't say which was the
    /// song's.
    public static func foundAgain(in songFolder: URL) -> AdoptedTab? {
        let names: [String]
        do {
            names = try FileManager.default.contentsOfDirectory(
                atPath: songFolder.path(percentEncoded: false))
        } catch {
            // A folder that can't be listed shows no tab: the song is added
            // without one, and a tab can be imported again.
            return nil
        }
        let tabs = names.compactMap(tabID(named:))
        guard tabs.count == 1, let id = tabs.first else { return nil }
        return AdoptedTab(id: id)
    }

    /// The identity a tab file named `name` is named for, spelled as
    /// ``fileName(of:kind:)`` spells it; nil for any other name.
    private static func tabID(named name: String) -> UUID? {
        let file = URL(filePath: name)
        guard TabFile.extensions.contains(file.pathExtension),
            let id = UUID(
                uuidString: String(
                    file.deletingPathExtension().lastPathComponent
                        .dropFirst(tabPrefix.count))),
            name == fileName(of: AdoptedTab(id: id), kind: file.pathExtension)
        else { return nil }
        return id
    }

    private static let tabPrefix = "tab-"

    /// The name of `tab`'s file of the kind `kind`: "tab-<id>.gp".
    private static func fileName(of tab: AdoptedTab, kind: String) -> String {
        "\(tabPrefix)\(tab.id.uuidString).\(kind)"
    }

    /// `tab`'s file beside the song, of whichever kind it is; nil when
    /// none is there.
    private static func file(of tab: AdoptedTab, in songFolder: URL) -> URL? {
        TabFile.extensions.lazy.map { songFolder.appending(path: fileName(of: tab, kind: $0)) }
            .first { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }

    /// Deletes `file`, which the journal no longer names.
    private static func deleteUnnamed(_ file: URL) {
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            // One left is a stray: no tab names it, so nothing reads it,
            // and stray tab files are never swept, as a journal set aside
            // may name one. It costs its bytes, and nothing breaks.
        }
    }
}
