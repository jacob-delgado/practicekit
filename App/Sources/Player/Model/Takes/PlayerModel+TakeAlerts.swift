import AppKit
import Library

/// The alerts for a take whose screen went as it was saved.
extension PlayerModel {
    /// Says in an alert that the take recorded along with the song `name`
    /// couldn't be saved, for `error`, its screen gone: with what to do,
    /// and a button that does the first of it, when there is one.
    static func sayTakeNotSaved(_ error: any Error, recordedWith name: String) {
        guard !(error is TakeGoneWithItsSong) else {
            sayTakeGoneWithItsSong(recordedWith: name)
            return
        }
        let failure = error as? LibraryProblems.TakeFolderFailure ?? .other
        let alert = NSAlert()
        alert.messageText = "Couldn't Save the Take"
        alert.informativeText =
            "The take recorded along with \(name) couldn't be saved. "
            + failure.whatToDo(song: name, then: "record it again")
        alert.addButton(withTitle: "OK")
        if failure.folderToShow != nil {
            alert.addButton(withTitle: "Show in Finder")
        } else if let disk = failure.spaceToFree {
            alert.addButton(withTitle: FreeUpSpaceButton.title(disk))
        }
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        if let folder = failure.folderToShow {
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        } else {
            FreeUpSpaceButton.open(failure.spaceToFree)
        }
    }

    /// Says in an alert that the take recorded along with the song `name`
    /// went to the Trash with it, unlisted: its sound was saved into the
    /// song's folder as the folder went, so it is there, but its row
    /// couldn't be kept for a song no longer in the library. Recording it
    /// again isn't asked for, as nothing was lost.
    private static func sayTakeGoneWithItsSong(recordedWith name: String) {
        let alert = NSAlert()
        alert.messageText = "The Take Went to the Trash with Its Song"
        alert.informativeText =
            "The take recorded along with \(name) was saved in its song's folder as the song "
            + "went to the Trash, so it isn't listed. Its recording is in that folder's takes "
            + "folder, in the Trash."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
