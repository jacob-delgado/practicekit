import AppKit
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary
import Reports
import UniformTypeIdentifiers

/// Opening a .practicekit file: a report opens for review in its own
/// window; a reply is taken into the journal, its suggestions waiting on
/// Today.
@MainActor
enum ReportFiles {
    /// Asks for a report or reply and opens it, a reply into `journal`; a
    /// file from a newer version offers `checkForUpdates`, where there is
    /// one.
    static func open(
        into journal: OpenJournal?, checkForUpdates: (() -> Void)?, reviewReport: (URL) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.title = "Open Report or Reply"
        panel.canChooseDirectories = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: PracticeReport.fileExtension) ?? .folder
        ]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(url, into: journal, checkForUpdates: checkForUpdates, reviewReport: reviewReport)
    }

    /// Opens `url`: a report for review, by `reviewReport`, or the file
    /// a window already reviewing it opened, to bring that window
    /// forward; a reply into `journal`, which says so when it isn't
    /// open. One another version made says what to do next, a newer one
    /// offering `checkForUpdates`.
    static func open(
        _ url: URL, into journal: OpenJournal?, checkForUpdates: (() -> Void)?,
        reviewReport: (URL) -> Void
    ) {
        let file: PracticeReport
        do {
            file = try PracticeReport.read(from: url)
        } catch let otherVersion as PracticeReport.OtherVersion {
            return refuse(otherVersion, checkForUpdates: checkForUpdates)
        } catch {
            return alert("This isn't a PracticeKit report this version can read.")
        }
        switch file.kind {
        case .report:
            reviewReport(QuitSaves.shared.reviewedFile(of: file.id) ?? url)
        case .reply:
            guard let journal else {
                return alert(
                    "Your practice history isn't open, so this reply wasn't taken in. Click Try Again in the PracticeKit window, then open the reply again."
                )
            }
            let location = OpenLibrary.current().location
            Task { await takeIn(file, to: journal, from: location) }
        }
    }

    /// Takes the reply `file` into `journal`, the songs it may name those
    /// of the library at `location`, listed away from the main actor
    /// without opening one, and says what it did.
    private static func takeIn(
        _ file: PracticeReport, to journal: OpenJournal, from location: LibraryLocation
    ) async {
        let songs: [(id: SongID, title: String)]
        do {
            let ids = try await LibraryScanner.songIDs(in: location)
            // In their folders' order, as a scan lists them: of two songs
            // with one title, a reply names the first.
            songs = try journal.journal.songs(withIDs: ids)
                .sorted { $0.key.folderName < $1.key.folderName }.map { ($0.key, $0.value.title) }
        } catch {
            // Without the songs, suggestions would lose the song they
            // name: better not taken in than taken in wrong.
            return alert(
                "Your library's songs couldn't be read, so this reply wasn't taken in. \(LibraryLocation.checkTheFolder) Then open the reply again."
            )
        }
        do {
            let taken = try file.takeIn(to: journal.journal, songs: songs)
            journal.people.reload()
            if taken != .nothing {
                NotificationCenter.default.post(name: .replyTakenIn, object: file.personID)
            }
            alert(Self.sentence(taken, from: file.reviewer), title: "Reply Received")
        } catch PracticeReport.ReplyFailure.unknownPerson {
            alert("This reply is for \(file.personName), who doesn't practice on this Mac.")
        } catch {
            alert("This reply could not be taken in.")
        }
    }

    /// What taking in a reply from `reviewer` did, `taken`, said plainly.
    private static func sentence(_ taken: IncomingReply.TakenIn, from reviewer: String) -> String {
        let brought =
            "comments are in your journal, and suggestions wait on Today for you to accept or decline"
        let tookBack = "what \(reviewer) took out since an earlier reply is gone"
        return switch (taken.brought > 0, taken.takenBack > 0) {
        case (true, false): "\(reviewer)'s reply is in: \(brought)."
        case (true, true): "\(reviewer)'s reply is in: \(brought). And \(tookBack)."
        case (false, true): "\(reviewer)'s reply is in: \(tookBack)."
        case (false, false):
            "Nothing in this reply is new: it was taken in before, or a later reply from \(reviewer) replaced it."
        }
    }

    /// Says `otherVersion`'s file can't be opened here, and what to do: a
    /// newer one's alert offers Check for Updates… where the app has it.
    private static func refuse(
        _ otherVersion: PracticeReport.OtherVersion, checkForUpdates: (() -> Void)?
    ) {
        let sentence = otherVersion.sentence(canCheckForUpdates: checkForUpdates != nil)
        guard case .newer = otherVersion, let checkForUpdates else { return alert(sentence) }
        let alert = NSAlert()
        alert.messageText = "Couldn't Open"
        alert.informativeText = sentence
        alert.addButton(withTitle: "Check for Updates…")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { checkForUpdates() }
    }

    private static func alert(_ message: String, title: String = "Couldn't Open") {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}

extension Notification.Name {
    /// A reply changed what its person has: its object is their identity.
    /// A screen showing them reads their comments and suggestions again,
    /// or it would offer one the reply took back.
    static let replyTakenIn = Notification.Name("PracticeKitReplyTakenIn")
}
