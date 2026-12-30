import AppKit
import Library
import SwiftUI

/// The alerts for a take whose screen went as it was saved.
extension PlayerModel {
    /// Says in an alert that the take recorded along with `song` couldn't
    /// be saved, for `error`, its screen gone: with what to do,
    /// and a button that does the first of it, when there is one, the
    /// default before OK, as the HIG keeps OK for an alert that only
    /// informs.
    static func sayTakeNotSaved(_ error: any Error, recordedWith song: Song) {
        guard !(error is TakeGoneWithItsSong) else {
            sayTakeGoneWithItsSong(recordedWith: song.name, id: song.id)
            return
        }
        let name = song.name
        let failure = error as? LibraryProblems.TakeFolderFailure ?? .other
        let alert = NSAlert()
        alert.messageText = takeNotSavedTitle
        alert.informativeText = takeNotSaved(failure, recordedWith: name)
        let action = takeNotSavedAction(failure)
        if let action { alert.addButton(withTitle: action) }
        alert.addButton(withTitle: "OK")
        let answer = alert.runModal()
        guard action != nil, answer == .alertFirstButtonReturn else { return }
        if let folder = failure.folderToShow {
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        } else {
            FreeUpSpaceButton.open(failure.spaceToFree)
        }
    }

    /// Says in an alert that the take recorded along with the song
    /// `name`, `id`, went to the Trash with it, unlisted for now: its
    /// sound was saved into the song's folder as the folder went, so it
    /// is there, and its row waits for the song to come back while the
    /// app runs (``TakeRows/Outcome/songGone``). Put Back, the default,
    /// puts the song back, through the windows, which list the Trash
    /// (``Notification/Name/songAskedBack``); Cancel leaves it there.
    /// Recording it again isn't asked for, as nothing was lost.
    static func sayTakeGoneWithItsSong(recordedWith name: String, id: Song.ID) {
        let alert = NSAlert()
        alert.messageText = takeGoneTitle
        alert.informativeText = takeGone(recordedWith: name)
        alert.addButton(withTitle: takeGonePutBack)
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        NotificationCenter.default.post(name: .songAskedBack, object: id)
    }
}

/// What the alerts say, named for them and their previews.
extension PlayerModel {
    /// The title of the alert a take not saved shows.
    static let takeNotSavedTitle = "Couldn't Save the Take"
    /// The title of the alert a take gone with its song shows.
    static let takeGoneTitle = "The take went to the Trash with its song."
    /// Its default button, which puts the song back.
    static let takeGonePutBack = "Put Back"

    /// A take recorded along with the song `name` not saved, for
    /// `failure`, and what to do.
    static func takeNotSaved(
        _ failure: LibraryProblems.TakeFolderFailure, recordedWith name: String
    ) -> String {
        "The take recorded along with “\(name)” couldn't be saved. "
            + failure.whatToDo(song: name, then: "record another take")
    }

    /// The button before OK, the default, that does the first of what to
    /// do: Show in Finder for a folder that can't be changed, or one that
    /// frees space on a full drive; none for anything else.
    static func takeNotSavedAction(_ failure: LibraryProblems.TakeFolderFailure) -> String? {
        if failure.folderToShow != nil { return "Show in Finder" }
        return failure.spaceToFree.map { FreeUpSpaceButton.title($0) }
    }

    /// A take recorded along with the song `name`, saved as the song
    /// went to the Trash, listed if the song comes back before Quit: Put
    /// Back does it now.
    static func takeGone(recordedWith name: String) -> String {
        "The take recorded along with “\(name)” was saved in its song's folder as the song "
            + "went to the Trash. Click Put Back to bring the song back, and the take is listed "
            + "with the rest. Or put it back later from the sidebar's Trash, before you quit."
    }
}

#if DEBUG
    /// A take of Harbor Road not saved, for `failure` (``AlertWords``).
    @MainActor
    private func takeNotSavedWords(_ failure: LibraryProblems.TakeFolderFailure) -> some View {
        AlertWords(
            title: PlayerModel.takeNotSavedTitle,
            message: PlayerModel.takeNotSaved(failure, recordedWith: "Harbor Road"),
            buttons: [PlayerModel.takeNotSavedAction(failure)].compactMap(\.self) + ["OK"])
    }

    #Preview("A take not saved, its folder locked") {
        takeNotSavedWords(
            .notAllowed(folder: URL(filePath: "/Music/PracticeKit/Songs/Harbor Road/takes")))
    }

    #Preview("A take not saved, the Mac out of space") {
        takeNotSavedWords(.diskFull(.startup))
    }

    #Preview("A take not saved, its song's folder gone") {
        takeNotSavedWords(.songFolderGone)
    }

    #Preview("A take gone to the Trash with its song") {
        AlertWords(
            title: PlayerModel.takeGoneTitle,
            message: PlayerModel.takeGone(recordedWith: "Harbor Road"),
            buttons: [PlayerModel.takeGonePutBack, "Cancel"])
    }
#endif
