import AppKit
import AudioEngine
import Backup
import Library
import UniformTypeIdentifiers

/// File → Back Up Library… and Restore from Backup…, with the standard save
/// and open panels. A restore says what it added, and the windows read their
/// songs and people again.
@MainActor
enum BackupActions {
    static func backUp() {
        let open = OpenLibrary.current()
        guard let journal = open.journal else { return report("The journal could not be opened.") }
        let panel = NSSavePanel()
        panel.title = "Back Up Library"
        panel.nameFieldStringValue =
            "PracticeKit Backup \(Date.now.formatted(.iso8601.year().month().day())).\(LibraryBackup.fileExtension)"
        panel.message =
            "Songs' info, practice setups, sections and chords, your whole journal, and everyone's rigs. Not the stems."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let backup: LibraryBackup
        do {
            backup = try LibraryBackup(
                library: open.location, journal: journal, rigs: RigStore().saved())
            try backup.write(to: url)
        } catch {
            return report(
                "The backup could not be saved there. Choose another place and try again.")
        }
        if !backup.leftOut.isEmpty {
            report(
                "Some files of \(backup.leftOut.formatted(.list(type: .and))) couldn't be read, "
                    + "so the backup has everything else. Check that your library's drive is "
                    + "connected, then back up again.",
                title: "Some Song Files Weren't Backed Up")
        }
    }

    static func restore() {
        let open = OpenLibrary.current()
        guard let journal = open.journal else { return report("The journal could not be opened.") }
        let panel = NSOpenPanel()
        panel.title = "Restore from Backup"
        panel.allowedContentTypes = [
            UTType(filenameExtension: LibraryBackup.fileExtension) ?? .json
        ]
        panel.message =
            "Adds what the backup has that this Mac doesn't. A song in another group there goes where it was moved last; nothing else here is replaced."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let backup = try LibraryBackup.read(from: url)
            let summary = try backup.restore(into: open.location, journal: journal)
            let rigs = RigStore().restore(backup.rigs)
            NotificationCenter.default.post(name: .libraryChanged, object: nil)
            NotificationCenter.default.post(name: .peopleChanged, object: nil)
            report(
                "Restored \(summary.records) journal records, \(summary.songFiles) song files and \(rigs) people's rigs. Songs without stems can play again once you import them.",
                title: "Backup Restored")
        } catch {
            report("This file isn't a PracticeKit backup this version can read.")
        }
    }

    private static func report(_ message: String, title: String = "Couldn't Finish") {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
