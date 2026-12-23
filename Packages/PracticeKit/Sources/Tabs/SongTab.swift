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

    /// Removes the song's tab, `tab`: has the journal forget it with
    /// `forget`, and only then moves its file to the Trash with `trash`,
    /// which returns where it went there, for Undo to put it back
    /// (``putBack(_:from:in:keep:)``). The file stays should `forget`
    /// throw. Nil with no file to move, or when the Trash won't take it,
    /// as on a drive without one: it stays beside the song, unnamed, for
    /// Undo to name again.
    public static func remove(
        _ tab: AdoptedTab, from songFolder: URL, trash: (URL) throws -> URL,
        forget: () throws -> Void
    ) throws -> URL? {
        try forget()
        guard let file = file(of: tab, in: songFolder) else { return nil }
        do {
            return try trash(file)
        } catch {
            // Left beside the song: no tab names it, so nothing reads it
            // until Undo names it again.
            return nil
        }
    }

    /// Puts back `tab`, removed: moves its file from `trashed`, where it
    /// went in the Trash, back beside the song in `songFolder`, then has
    /// the journal name it again with `keep`. Should `keep` throw, the
    /// file goes back to the Trash. With no file in the Trash, emptied
    /// since, or nil, as the Trash never took it, the tab is named again
    /// as it is: its file beside the song, or none, which the player says
    /// it can't read, with Import Tab Again.
    public static func putBack(
        _ tab: AdoptedTab, from trashed: URL?, in songFolder: URL, keep: () throws -> Void
    ) throws {
        let files = FileManager.default
        guard let trashed, files.fileExists(atPath: trashed.path(percentEncoded: false)) else {
            return try keep()
        }
        let file = songFolder.appending(path: fileName(of: tab, kind: trashed.pathExtension))
        try files.moveItem(at: trashed, to: file)
        do {
            try keep()
        } catch {
            do {
                try files.moveItem(at: file, to: trashed)
            } catch {
                // Left beside the song, unnamed: a stray, as a file
                // deleteUnnamed couldn't delete is.
            }
            throw error
        }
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
