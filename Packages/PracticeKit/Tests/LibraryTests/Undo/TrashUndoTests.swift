import Foundation
import Library
import PracticeVocabulary
import Testing

/// Edit › Undo and Redo of moving songs to the Trash and putting them
/// back, as Finder offers them, in one window and across two.
@MainActor
struct TrashUndoTests {
    /// A window's Edit menu: an undo manager whose groups close when each
    /// event does, as a click's or a key press's do.
    @MainActor
    final class EditMenu {
        let undoManager = UndoManager()

        init() {
            undoManager.groupsByEvent = false
        }

        /// Does `work` as one event.
        func event(_ work: () -> Void) {
            undoManager.beginUndoGrouping()
            work()
            undoManager.endUndoGrouping()
        }

        /// What Edit › Undo is named after "Undo"; nil when it is dimmed.
        var undoName: String? { undoManager.canUndo ? undoManager.undoActionName : nil }
        /// What Edit › Redo is named after "Redo"; nil when it is dimmed.
        var redoName: String? { undoManager.canRedo ? undoManager.redoActionName : nil }

        /// Lets what waits for the event under way to finish run.
        func settle() async {
            await Task.yield()
        }
    }

    /// The songs in the Trash, shared by every window, as the library's
    /// folders hold them.
    @MainActor
    final class Trash {
        var songs: Set<SongID> = []
    }

    /// A window's commands: Move to Trash and Put Back, each offering its
    /// undo as it succeeds, as the app's do.
    @MainActor
    final class Window {
        let menu = EditMenu()
        let undo = TrashUndo()
        let trash: Trash

        init(trash: Trash) {
            self.trash = trash
            undo.undoManager = menu.undoManager
        }

        func moveToTrash(_ song: SongID) {
            trash.songs.insert(song)
            undo.moved(song) { [weak self] in self?.putBack(song) }
        }

        func putBack(_ song: SongID) {
            trash.songs.remove(song)
            undo.putBack(song) { [weak self] in self?.moveToTrash(song) }
        }
    }

    @Test func undoMoveToTrashPutsTheSongBackAndRedoMovesItAgain() {
        // Arrange
        let window = Window(trash: Trash())
        let song = SongID()
        window.menu.event { window.moveToTrash(song) }
        let offered = window.menu.undoName

        // Act: undo
        window.menu.undoManager.undo()

        // Assert: back, and Redo offered
        #expect(offered == TrashUndo.movingName)
        #expect(window.trash.songs.isEmpty)
        #expect(window.menu.redoName == TrashUndo.movingName)

        // Act: redo
        window.menu.undoManager.redo()

        // Assert: in the Trash again, and Undo offered again
        #expect(window.trash.songs == [song])
        #expect(window.menu.undoName == TrashUndo.movingName)
    }

    @Test func undoPutBackMovesTheSongAgainAndRedoPutsItBack() {
        // Arrange
        let window = Window(trash: Trash())
        let song = SongID()
        window.trash.songs = [song]
        window.menu.event { window.putBack(song) }
        let offered = window.menu.undoName

        // Act: undo
        window.menu.undoManager.undo()

        // Assert: in the Trash again, and Redo offered
        #expect(offered == TrashUndo.puttingBackName)
        #expect(window.trash.songs == [song])
        #expect(window.menu.redoName == TrashUndo.puttingBackName)

        // Act: redo
        window.menu.undoManager.redo()

        // Assert: back, and Undo offered again
        #expect(window.trash.songs.isEmpty)
        #expect(window.menu.undoName == TrashUndo.puttingBackName)
    }

    /// A song put back from the sidebar after its move ends Undo Move to
    /// Trash, which would look for its folder in the Trash; the move of
    /// another song stays to undo after it.
    @Test func aSongPutBackAnotherWayEndsTheUndoOfItsMoveAlone() async {
        // Arrange
        let window = Window(trash: Trash())
        let (kept, putBack) = (SongID(), SongID())
        window.menu.event { window.moveToTrash(kept) }
        window.menu.event { window.moveToTrash(putBack) }

        // Act: put back from the sidebar
        window.menu.event { window.putBack(putBack) }
        await window.menu.settle()

        // Assert: Undo Put Back offered
        #expect(window.menu.undoName == TrashUndo.puttingBackName)

        // Act: undo it
        window.menu.undoManager.undo()

        // Assert: the other song's move is next
        #expect(window.trash.songs == [kept, putBack])
        #expect(window.menu.undoName == TrashUndo.movingName)

        // Act: undo that
        window.menu.undoManager.undo()

        // Assert: nothing of the song put back is left to undo
        #expect(window.trash.songs == [putBack])
        #expect(window.menu.undoName == nil)
    }

    /// A song put back in another window ends what Undo and Redo offered
    /// of it here; the window that put it back offers its own.
    @Test func aSongPutBackInAnotherWindowEndsItsUndoHere() async {
        // Arrange
        let trash = Trash()
        let (here, there) = (Window(trash: trash), Window(trash: trash))
        let song = SongID()
        here.menu.event { here.moveToTrash(song) }

        // Act
        there.menu.event { there.putBack(song) }
        await here.menu.settle()

        // Assert
        #expect(here.menu.undoName == nil)
        #expect(there.menu.undoName == TrashUndo.puttingBackName)
    }

    /// A window whose content goes ends what it offered: its commands are
    /// gone with it.
    @Test func endingAllLeavesNothingToUndoOrRedo() async {
        // Arrange
        let window = Window(trash: Trash())
        let (moved, undone) = (SongID(), SongID())
        window.menu.event { window.moveToTrash(moved) }
        window.menu.event { window.moveToTrash(undone) }
        window.menu.undoManager.undo()

        // Act
        window.undo.endAll()
        await window.menu.settle()

        // Assert
        #expect(window.menu.undoName == nil)
        #expect(window.menu.redoName == nil)
    }

    /// What was offered under the window's earlier undo manager ends
    /// there, not in the one the window has now: its target would be
    /// gone, and Undo would reach for it.
    @Test func whatWasOfferedEndsInTheUndoManagerItWasOfferedIn() async {
        // Arrange: offered, then the window given another undo manager
        let window = Window(trash: Trash())
        window.menu.event { window.moveToTrash(SongID()) }
        let another = UndoManager()
        window.undo.undoManager = another

        // Act
        window.undo.endAll()
        await window.menu.settle()

        // Assert
        #expect(window.menu.undoName == nil)
        withExtendedLifetime(another) {}
    }

    /// A window's offers go with it: the undo manager doesn't keep their
    /// target, so Undo would reach for one that's gone.
    @Test func whatWasOfferedGoesWithTheWindow() {
        // Arrange
        let menu = EditMenu()
        var undo: TrashUndo? = TrashUndo()
        undo?.undoManager = menu.undoManager
        // In a pool of its own, as an event's is: listing the windows
        // holds each until the pool drains.
        autoreleasepool { menu.event { undo?.moved(SongID()) {} } }

        // Act
        undo = nil

        // Assert
        #expect(menu.undoName == nil)
    }

    /// A command in a window that has no undo manager yet still ends
    /// what other windows offered of its song.
    @Test func aCommandWithNoUndoManagerStillEndsTheOthersOffers() async {
        // Arrange
        let trash = Trash()
        let (here, there) = (Window(trash: trash), Window(trash: trash))
        let song = SongID()
        here.menu.event { here.moveToTrash(song) }
        there.undo.undoManager = nil

        // Act
        there.putBack(song)
        await here.menu.settle()

        // Assert
        #expect(here.menu.undoName == nil)
    }

    /// A song moved by a command that offers no Undo, as when the journal
    /// couldn't note it, ends what every window offered of it.
    @Test func aSongMovedWithNoUndoOfItsOwnEndsEveryOffer() async {
        // Arrange
        let trash = Trash()
        let (here, there) = (Window(trash: trash), Window(trash: trash))
        let song = SongID()
        here.menu.event { here.moveToTrash(song) }

        // Act
        there.undo.ended(song)
        await here.menu.settle()

        // Assert
        #expect(here.menu.undoName == nil)
    }
}
