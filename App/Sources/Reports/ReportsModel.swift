import AppKit
import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary
import Reports
import SwiftUI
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
            return alert(Self.unreadable)
        }
        switch file.kind {
        case .report:
            reviewReport(QuitSaves.shared.reviewedFile(of: file.id) ?? url)
        case .reply:
            guard let journal else { return alert(Self.journalClosed) }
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
        let songs: Set<SongID>
        do {
            let ids = try await LibraryScanner.songIDs(in: location)
            songs = Set(try journal.journal.songs(withIDs: ids).keys)
        } catch {
            // Without the songs, suggestions would lose the song they
            // name: better not taken in than taken in wrong.
            return alert(Self.songsUnread)
        }
        do {
            #if DEBUG
                try UITestJournal.refuseReplyIfAsked()
            #endif
            let taken = try file.takeIn(to: journal.journal, songs: songs)
            journal.people.reload()
            if taken != .nothing {
                NotificationCenter.default.post(name: .replyTakenIn, object: file.personID)
            }
            alert(Self.sentence(taken, from: file.reviewer), title: Self.replyReceived)
        } catch PracticeReport.ReplyFailure.unknownPerson {
            alert(Self.notPracticingHere(file.personName))
        } catch {
            // The history couldn't be read or saved: the file is read, so
            // trying again needs nothing of the person but the click.
            if askToTryAgain(Self.notTakenIn) { await takeIn(file, to: journal, from: location) }
        }
    }

    /// What taking in a reply from `reviewer` did, `taken`, said plainly.
    static func sentence(_ taken: IncomingReply.TakenIn, from reviewer: String) -> String {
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
        alert.messageText = couldNotOpen
        alert.informativeText = sentence
        alert.addButton(withTitle: checkForUpdatesTitle)
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { checkForUpdates() }
    }

    /// Says `message`, offering Try Again, the default, and Cancel:
    /// whether Try Again was clicked.
    private static func askToTryAgain(_ message: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = couldNotOpen
        alert.informativeText = message
        alert.addButton(withTitle: tryAgainTitle)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private static func alert(_ message: String, title: String = couldNotOpen) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}

/// What opening a report or a reply says, named for the alerts and their
/// previews.
extension ReportFiles {
    /// The title of every alert but a reply's taken in.
    static let couldNotOpen = "Couldn't Open"
    /// The title of a reply's taken in.
    static let replyReceived = "Reply Received"
    /// The button a newer version's file offers.
    static let checkForUpdatesTitle = "Check for Updates…"
    /// The button a reply not taken in offers.
    static let tryAgainTitle = "Try Again"
    /// A file that is no report or reply this version reads.
    static let unreadable = "This isn't a PracticeKit report this version can read."
    /// A reply opened while the journal is closed.
    static let journalClosed =
        "Your practice history isn't open, so this reply wasn't taken in. Click Try Again in "
        + "the PracticeKit window, then open the reply again."
    /// A reply whose songs couldn't be listed.
    static let songsUnread =
        "Your library's songs couldn't be read, so this reply wasn't taken in. "
        + "\(LibraryLocation.checkTheFolder) Then open the reply again."
    /// A reply the practice history couldn't take in, and what to do.
    static let notTakenIn =
        "This reply wasn’t taken in: your practice history couldn’t be read or saved. "
        + "Click Try Again to take it in."

    /// A reply for `person`, who isn't one of this Mac's.
    static func notPracticingHere(_ person: String) -> String {
        "This reply is for \(person), who doesn't practice on this Mac."
    }
}

#if DEBUG
    #Preview("A reply received, its comments and suggestions in") {
        AlertWords(
            title: ReportFiles.replyReceived,
            message: ReportFiles.sentence(
                IncomingReply.TakenIn(brought: 3, takenBack: 0), from: "Ms. Rivera"),
            buttons: ["OK"])
    }

    #Preview("A reply received again, nothing new") {
        AlertWords(
            title: ReportFiles.replyReceived,
            message: ReportFiles.sentence(.nothing, from: "Ms. Rivera"), buttons: ["OK"])
    }

    #Preview("A file from a newer version") {
        AlertWords(
            title: ReportFiles.couldNotOpen,
            message: PracticeReport.OtherVersion.newer(.reply).sentence(canCheckForUpdates: true),
            buttons: [ReportFiles.checkForUpdatesTitle, "Cancel"])
    }

    #Preview("A report from an earlier version") {
        AlertWords(
            title: ReportFiles.couldNotOpen,
            message: PracticeReport.OtherVersion.older(personName: "Sam")
                .sentence(canCheckForUpdates: true),
            buttons: ["OK"])
    }

    #Preview("A reply the history couldn't take in") {
        AlertWords(
            title: ReportFiles.couldNotOpen, message: ReportFiles.notTakenIn,
            buttons: [ReportFiles.tryAgainTitle, "Cancel"])
    }

    #Preview("A reply while the history is closed") {
        AlertWords(
            title: ReportFiles.couldNotOpen, message: ReportFiles.journalClosed, buttons: ["OK"])
    }
#endif

extension Notification.Name {
    /// A reply changed what its person has: its object is their identity.
    /// A screen showing them reads their comments and suggestions again,
    /// or it would offer one the reply took back.
    static let replyTakenIn = Notification.Name("PracticeKitReplyTakenIn")
}
