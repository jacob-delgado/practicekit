import Foundation
import Journal
import Library
import SongTempo
import Testing

/// A player's tempo changes, offered to Edit › Undo and Redo.
@MainActor
struct TempoEditorTests {
    /// A window's Edit menu: an undo manager whose groups close when each
    /// event does.
    @MainActor
    private final class EditMenu {
        let undoManager = UndoManager()

        init() {
            undoManager.groupsByEvent = false
        }

        /// Does `work` as one event, as a click or a key press does.
        func event(_ work: () -> Void) {
            undoManager.beginUndoGrouping()
            work()
            undoManager.endUndoGrouping()
        }
    }

    /// An editor for `song` with what it shows and the problems it says.
    private static func editor(
        of song: PlayedSong, problems: LibraryProblems = LibraryProblems(),
        corrector: TempoCorrector? = nil
    ) -> (TempoEditor, Shown) {
        let shown = Shown()
        let editor = TempoEditor(
            corrector: corrector ?? TempoCorrector(journal: song.journal), problems: problems
        ) { shown.info = $1 }
        return (editor, shown)
    }

    /// The info a player shows, as the editor last set it.
    @MainActor
    private final class Shown {
        var info: SongInfo?
    }

    @Test func undoPutsTheTempoBackAndShowsIt() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let (editor, shown) = Self.editor(of: song)
        menu.event { editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }

        // Act
        menu.undoManager.undo()

        // Assert
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [70, 84])
        #expect(shown.info?.fullSpeedBPM == 184)
        #expect(menu.undoManager.redoActionName == TempoEditor.undoName)
    }

    @Test func redoSavesTheChangeAgain() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let (editor, shown) = Self.editor(of: song)
        menu.event { editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }
        menu.undoManager.undo()

        // Act
        menu.undoManager.redo()

        // Assert
        #expect(song.savedTempo == 92)
        #expect(song.tempos == [35, 42])
        #expect(shown.info?.fullSpeedBPM == 92)
        #expect(menu.undoManager.canUndo)
    }
}
