import Foundation
import Library
import PracticeVocabulary
import SongTempo

/// A window's Edit menu: an undo manager whose groups close when each event
/// does. A window's opens one only for an event that registers something;
/// here each `event` has one, so an event that registers nothing leaves an
/// empty group, an Undo with no name.
@MainActor
final class EditMenu {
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

    /// What Edit › Undo is named after "Undo", empty when it has no name.
    var undoName: String { undoManager.undoActionName }

    /// Edit › Undo.
    func undo() {
        undoManager.undo()
    }

    /// Edit › Redo.
    func redo() {
        undoManager.redo()
    }

    /// Lets what waits for the event under way to finish run.
    func settle() async {
        await Task.yield()
    }
}

/// A player's tempo changes, as a window holds them: the editor, the tempo it
/// last showed, and the problems it said.
@MainActor
final class Player {
    /// What the player shows of its song.
    @MainActor
    final class Screen {
        var tempo: SongTempo?
    }

    let editor: TempoEditor
    let problems = LibraryProblems()
    let screen = Screen()

    /// A player of `song`, saving with `corrector`, a new one by default.
    init(of song: PlayedSong, corrector: TempoCorrector? = nil) {
        editor = TempoEditor(
            corrector: corrector ?? TempoCorrector(journal: song.journal), problems: problems
        ) { [screen] in screen.tempo = $1 }
    }

    /// The tempo the player shows.
    var shownTempo: Int? { screen.tempo?.fullSpeedBPM }
}
