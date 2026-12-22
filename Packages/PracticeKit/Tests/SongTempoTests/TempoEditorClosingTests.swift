import Foundation
import Library
import SongTempo
import Testing

/// Edit › Undo of a player's tempo changes as the player closes: nothing
/// offered once it has, and nothing left behind once its editor goes. The
/// undo manager keeps whatever it calls unretained, so an Undo left
/// behind would call into an editor that's gone.
@MainActor
struct TempoEditorClosingTests {
    /// A change whose save failed, tried again from the window's notice
    /// once the player has closed, as Try Again does wherever it is.
    @Test func aChangeTriedAgainOnceThePlayerClosedOffersNoUndo() throws {
        // Arrange: halving, which can't be saved, then the player closes
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        let player = Player(of: song)
        song.fillDisk()
        player.editor.change(.halve, of: song.song, undoingWith: menu.undoManager)
        player.editor.close()
        song.disk.free()

        // Act
        menu.event { player.problems.tryAgain() }

        // Assert: saved, with no Undo Change Song Tempo of a song no
        // longer open
        #expect(song.savedTempo == 92)
        #expect(menu.undoName.isEmpty)
    }

    @Test func whatWasOfferedGoesWithTheEditor() throws {
        // Arrange: halved
        let song = try PlayedSong()
        defer { song.remove() }
        let menu = EditMenu()
        var player: Player? = Player(of: song)
        menu.event {
            player?.editor.change(.halve, of: song.song, undoingWith: menu.undoManager)
        }

        // Act
        player = nil

        // Assert
        #expect(!menu.undoManager.canUndo)
    }
}
