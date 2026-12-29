import Foundation
import Journal
import Testing

/// A folder of a test's own, holding the journal's folder, `Journal`, and
/// removed with all in it as the test ends, whatever its permissions.
final class TemporaryFolder {
    /// The test's folder.
    let root: URL

    /// Where the test keeps its journal.
    var journal: URL { root.appending(path: "Journal", directoryHint: .isDirectory) }

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(
            path: "JournalStoreTests \(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        Self.openUp(root)
        do {
            try FileManager.default.removeItem(at: root)
        } catch {
            Issue.record(error, "the test's folder stays behind")
        }
    }

    /// Keeps a journal in the folder, holding `name`.
    @MainActor
    func keepJournal(holding name: String, as role: Person.Role = .student) throws {
        try Journal(storage: .folder(journal)).addPerson(named: name, role: role)
    }

    /// Writes the journal's version file as a build of this version and
    /// shape writes it, naming the raw values it knew, `values`, or, as
    /// builds before the fingerprint did, none.
    @MainActor
    func writeVersion(knowing values: String?) throws {
        let text =
            "version \(Journal.schemaVersion)\nshape \(Journal.shape.fingerprint)\n"
            + (values.map { "values \($0)\n" } ?? "")
        try Data(text.utf8).write(to: file("journal.version"))
    }

    /// The fingerprint of the raw values a build other than this one knew.
    static let anotherBuildsValues = String(repeating: "f", count: 64)

    /// The journal's file `name`.
    func file(_ name: String) -> URL { journal.appending(path: name) }

    /// Whether the journal's folder holds `name`.
    func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: file(name).path(percentEncoded: false))
    }

    /// The text of the journal's file `name`.
    func text(of name: String) throws -> String {
        try String(contentsOf: file(name), encoding: .utf8)
    }

    /// The names of what is beside the journal's folder: the journals
    /// set aside.
    func asides() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.path(percentEncoded: false))
            .filter { $0 != "Journal" }.sorted()
    }

    /// The folder `name` beside the journal's.
    func beside(_ name: String) -> URL { root.appending(path: name, directoryHint: .isDirectory) }

    /// `date` as a set-aside journal's name gives it, to the second.
    static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter.string(from: date)
    }

    /// Sets `url`'s POSIX permissions to `mode`.
    func setPermissions(_ mode: Int, of url: URL) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: mode], ofItemAtPath: url.path(percentEncoded: false))
    }

    /// Lets the owner into `folder` and everything in it, so it can go.
    private static func openUp(_ folder: URL) {
        let manager = FileManager.default
        let path = folder.path(percentEncoded: false)
        do {
            try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
            for name in try manager.contentsOfDirectory(atPath: path) {
                let item = folder.appending(path: name)
                var isFolder: ObjCBool = false
                manager.fileExists(atPath: item.path(percentEncoded: false), isDirectory: &isFolder)
                if isFolder.boolValue {
                    openUp(item)
                } else {
                    try manager.setAttributes(
                        [.posixPermissions: 0o644], ofItemAtPath: item.path(percentEncoded: false))
                }
            }
        } catch {
            Issue.record(error, "the test's folder couldn't be opened up to remove")
        }
    }
}
