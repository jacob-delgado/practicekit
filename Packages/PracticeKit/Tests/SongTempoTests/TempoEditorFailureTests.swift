import Foundation
import Library
import SongTempo
import Testing

/// Edit › Undo and Redo of a player's tempo changes when one can't be saved:
/// never a menu item that does nothing, nor one that does the wrong thing.
@MainActor
struct TempoEditorFailureTests {
    @Test func aFailedUndoEndsUndoOfTheChangesBefore() async throws {
        // Arrange: halved, then 120 typed; its undo can't be saved
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        menu.event { player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }
        menu.event {
            player.editor.change(.typed(bpm: 120), of: song.song, undoingWith: menu.undoManager)
        }
        song.fillDisk()

        // Act
        menu.undo()
        await menu.settle()

        // Assert: said, and Undo of the halving couldn't step past the 120
        // still saved
        #expect(song.savedTempo == 120)
        #expect(player.problems.message != nil)
        #expect(!menu.undoManager.canUndo)
    }

    @Test func aFailedRedoEndsRedoOfTheUndosBefore() async throws {
        // Arrange: halved, then 120 typed, both undone; the halving's redo
        // can't be saved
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
        song.fillDisk()

        // Act
        menu.redo()
        await menu.settle()

        // Assert: Redo of the 120 couldn't come before the halving
        #expect(song.savedTempo == 184)
        #expect(!menu.undoManager.canRedo)
    }

    @Test func aChangePartlySavedEndsUndoOfTheChangesBefore() async throws {
        // Arrange: halved
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        menu.event { player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }
        song.fillDisk(lockingTheSong: true)

        // Act: 120 typed, saved without its runs
        player.editor.change(.typed(bpm: 120), of: song.song, undoingWith: menu.undoManager)
        await menu.settle()

        // Assert: the tempo saved is shown, and Undo of the halving
        // couldn't step past it
        #expect(song.savedTempo == 120)
        #expect(player.shownTempo == 120)
        #expect(!menu.undoManager.canUndo)
    }

    @Test func tryingAFailedUndoAgainOffersNoRedoAsAnUndo() async throws {
        // Arrange: halved, and its undo partly done
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        menu.event { player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager) }
        song.fillDisk(lockingTheSong: true)
        menu.undo()
        await menu.settle()
        try song.disk.free()

        // Act
        menu.event { player.problems.tryAgain() }

        // Assert: put back, and no Undo Change Song Tempo, which would be
        // Redo of the halving, doing nothing
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [70, 84])
        #expect(player.shownTempo == 184)
        #expect(menu.undoName.isEmpty)
    }

    @Test func tryingAFailedChangeAgainOffersItsUndo() throws {
        // Arrange: halving, which can't be saved
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        song.fillDisk()
        player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager)
        try song.disk.free()

        // Act
        menu.event { player.problems.tryAgain() }

        // Assert
        #expect(song.savedTempo == 92)
        #expect(menu.undoManager.canUndo)
    }
}
