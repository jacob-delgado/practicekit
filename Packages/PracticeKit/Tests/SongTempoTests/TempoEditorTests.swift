import Foundation
import Journal
import Library
import SongTempo
import Testing

/// A player's tempo changes, offered to Edit › Undo and Redo.
@MainActor
struct TempoEditorTests {
    @Test func undoPutsTheTempoBackAndShowsIt() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        menu.event { player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }

        // Act
        menu.undo()

        // Assert
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [70, 84])
        #expect(player.shownTempo == 184)
        #expect(menu.undoManager.redoActionName == TempoEditor.undoName)
    }

    @Test func undoStepsBackThroughTheChangesMadeHereOneAtATime() throws {
        // Arrange: halved, then 120 typed
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        menu.event { player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }
        menu.event {
            player.editor.change(.typed(bpm: 120), of: song.song, undoingWith: menu.undoManager)
        }
        menu.undo()

        // Act
        menu.undo()

        // Assert
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [70, 84])
        #expect(player.shownTempo == 184)
    }

    @Test func redoStepsForwardThroughTheChangesUndone() throws {
        // Arrange: halved, then 120 typed; both undone, then one redone
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        menu.event { player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }
        menu.event {
            player.editor.change(.typed(bpm: 120), of: song.song, undoingWith: menu.undoManager)
        }
        menu.undo()
        menu.undo()
        menu.redo()

        // Act
        menu.redo()

        // Assert
        #expect(song.savedTempo == 120)
        #expect(song.tempos == [46, 55])
    }

    @Test func aChangeMadeElsewhereEndsUndoHere() async throws {
        // Arrange: halved here, then 120 typed in another window, then 60
        // here, before this window heard of either
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let here = EditMenu()
        let player = Player(of: song, corrector: corrector)
        let elsewhere = EditMenu()
        let otherPlayer = Player(of: song, corrector: corrector)
        here.event { player.editor.change(.halve, of: song.song, undoingWith: here.undoManager) }
        let heard = corrector.corrections.count
        elsewhere.event {
            otherPlayer.editor.change(
                .typed(bpm: 120), of: song.song, undoingWith: elsewhere.undoManager)
        }
        here.event {
            player.editor.change(.typed(bpm: 60), of: song.song, undoingWith: here.undoManager)
        }

        // Act
        player.editor.endUndo(
            ifChangedElsewhereAfter: heard, ofSong: song.song.relativePath, on: here.undoManager)

        await here.settle()

        // Assert: no Undo here, which couldn't step back past the other
        // window's change
        #expect(!here.undoManager.canUndo)
        #expect(elsewhere.undoManager.canUndo)
    }

    @Test func changesMadeHereKeepUndo() async throws {
        // Arrange: halved, then 120 typed, both here
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let menu = EditMenu()
        let player = Player(of: song, corrector: corrector)
        let heard = corrector.corrections.count
        menu.event { player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }
        menu.event {
            player.editor.change(.typed(bpm: 120), of: song.song, undoingWith: menu.undoManager)
        }

        // Act
        player.editor.endUndo(
            ifChangedElsewhereAfter: heard, ofSong: song.song.relativePath, on: menu.undoManager)

        await menu.settle()

        // Assert
        #expect(menu.undoManager.canUndo)
    }

    @Test func redoSavesTheChangeAgain() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        menu.event { player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }
        menu.undo()

        // Act
        menu.redo()

        // Assert
        #expect(song.savedTempo == 92)
        #expect(song.tempos == [35, 42])
        #expect(player.shownTempo == 92)
        #expect(menu.undoManager.canUndo)
    }
}
