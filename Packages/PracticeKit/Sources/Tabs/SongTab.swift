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
    /// `forget`, and only then deletes its file, which stays should
    /// `forget` throw.
    public static func remove(
        _ tab: AdoptedTab, from songFolder: URL, forget: () throws -> Void
    ) throws {
        try forget()
        if let file = file(of: tab, in: songFolder) { deleteUnnamed(file) }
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
