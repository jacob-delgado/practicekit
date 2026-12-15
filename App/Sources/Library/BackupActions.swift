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
        panel.nameFieldStringValue = LibraryBackup.suggestedName(at: .now)
        panel.message =
            "What each song has of yours (its \(songsCarry)), your whole journal, the replies you sent, and everyone's rigs. Not the separated tracks or your recordings: copy the library folder for those."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let backup: LibraryBackup
        do {
            backup = try LibraryBackup(
                library: open.location, journal: journal,
                rigs: RigStore(defaults: AppSettings.store).saved())
        } catch {
            return report(
                "Couldn't read your library to back it up. Check that its drive is connected, then back up again."
            )
        }
        do {
            try backup.write(to: url)
        } catch {
            return report(
                "The backup couldn't be saved there. Check that there's free space, or choose another place, then back up again."
            )
        }
        if let leftOut = leftOutSentence(of: backup) {
            report(leftOut, title: "Some Files Weren't Backed Up")
        }
    }

    /// What a backup carries of each song, from the files it carries:
    /// "info, practice setup, … tuning and capo".
    private static var songsCarry: String {
        LibraryBackup.whatEachSongCarries.formatted(.list(type: .and))
    }

    /// What `backup` left out, and what to do, or nil when it has it all.
    private static func leftOutSentence(of backup: LibraryBackup) -> String? {
        let (folders, songs) = (backup.unopenedFolders, backup.songsWithUnreadFiles)
        guard !folders.isEmpty || !songs.isEmpty || !backup.unreadReplies.isEmpty else {
            return nil
        }
        var sentences: [String] = []
        if !folders.isEmpty {
            let isOne = folders.count == 1
            sentences.append(
                "Couldn't open the \(isOne ? "folder" : "folders") "
                    + "\(folders.map { "“\($0)”" }.formatted(.list(type: .and))) in your library, "
                    + "so the \(songsCarry) of the songs in \(isOne ? "it" : "them") "
                    + "aren't in the backup. Your practice with them is.")
        }
        if !songs.isEmpty {
            sentences.append(
                "Some files of \(songs.formatted(.list(type: .and))) couldn't be read, "
                    + "so they aren't in the backup.")
        }
        if !backup.unreadReplies.isEmpty {
            sentences.append(
                "Some of the replies you sent couldn't be read, so they aren't in the backup.")
        }
        let check =
            folders.isEmpty
            ? "Check that your library's drive is connected"
            : "Check that you can open \(folders.count == 1 ? "the folder" : "the folders") in Finder"
        sentences.append("Everything else is backed up. \(check), then back up again.")
        return sentences.joined(separator: " ")
    }

    static func restore() {
        let panel = NSOpenPanel()
        panel.title = "Restore from Backup"
        panel.allowedContentTypes = [
            UTType(filenameExtension: LibraryBackup.fileExtension) ?? .json
        ]
        panel.message =
            "Adds what the backup has that this Mac doesn't. A song in another group there goes where it was moved last, and a reviewer's reply stands as last sent; nothing else here is replaced."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        restore(from: url)
    }

    /// Restores the backup at `url`, saying what it added, or why not and
    /// what to do.
    private static func restore(from url: URL) {
        let open = OpenLibrary.current()
        guard let journal = open.journal else { return report("The journal could not be opened.") }
        let backup: LibraryBackup
        do {
            backup = try LibraryBackup.read(from: url)
        } catch {
            return unread(url, failure: error)
        }
        let summary: LibraryBackup.Summary
        do {
            summary = try backup.restore(into: open.location, journal: journal)
        } catch {
            return report(sentence(for: error))
        }
        let rigs = RigStore(defaults: AppSettings.store).restore(backup.rigs)
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
        open.people.reload()
        report(
            "Restored \(summary.records) journal records, \(summary.songFiles) song files, \(summary.replies) replies you sent and \(rigs) people's rigs."
                + takenBackSentence(summary.takenBack)
                + " A backup holds no separated tracks or recordings: a song without its separated tracks can play again once you import it.",
            title: "Backup Restored")
    }

    /// Says why the backup at `url` couldn't be read, with what to do:
    /// download it, try again once its drive is back, update, or choose
    /// another file.
    private static func unread(_ url: URL, failure: LibraryBackup.ReadFailure) {
        switch failure {
        case .notDownloaded:
            guard
                ask(
                    "This backup is in iCloud Drive and isn't downloaded to this Mac yet. Download it, then restore it again once it's downloaded.",
                    action: "Download")
            else { return }
            do {
                try FileManager.default.startDownloadingUbiquitousItem(at: url)
            } catch {
                report(
                    "Couldn't start the download. Open the backup's folder in Finder to download it, then restore it again."
                )
            }
        case .notOpened:
            if ask(
                "Couldn't open the backup. Check that its drive is connected, then try again. The backup file may be fine.",
                action: "Try Again")
            {
                restore(from: url)
            }
        case .newerVersion:
            report(sentence(for: .newerVersion))
        case .notABackup:
            if ask(
                "This file isn't a PracticeKit backup. Choose a file whose name ends in “.\(LibraryBackup.fileExtension)”.",
                action: "Choose Another File…")
            {
                restore()
            }
        }
    }

    /// Why a backup wasn't restored, and what to do.
    private static func sentence(for failure: LibraryBackup.RestoreFailure) -> String {
        switch failure {
        case .newerVersion:
            "This backup was made by a newer PracticeKit, so nothing in it was restored. Choose PracticeKit › Check for Updates…, then restore it again."
        case .songOutsideLibrary:
            "This file wasn't made by PracticeKit, so nothing in it was restored."
        case .notWritten:
            "Couldn't restore into your library. Check that your Mac has free space and, if your library is on an external drive, that it's connected, then try again. The backup file is fine."
        }
    }

    /// What a restore removed, as a later reply in the backup took it
    /// back: " 2 comments or suggestions a reviewer took back are gone.",
    /// or nothing.
    private static func takenBackSentence(_ count: Int) -> String {
        switch count {
        case 0: ""
        case 1: " 1 comment or suggestion a reviewer took back is gone."
        default: " \(count) comments or suggestions a reviewer took back are gone."
        }
    }

    private static func report(_ message: String, title: String = "Couldn't Finish") {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }

    /// Says `message` with `action` (Return) and Cancel (Escape); returns
    /// whether the person chose `action`.
    private static func ask(_ message: String, action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Couldn't Restore"
        alert.informativeText = message
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}
