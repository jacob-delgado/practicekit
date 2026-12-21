import Foundation
import PracticeVocabulary

/// Edit › Undo and Redo of moving songs to the Trash and putting them
/// back, in one window, as Finder offers them: Undo Move to Trash puts a
/// song back, and Redo moves it again; Undo Put Back moves it to the Trash
/// again, unasked, and Redo puts it back. Each is done by the window's own
/// command, which offers the opposite once it has done its work, so a
/// command that fails offers nothing. A song moved or put back by a
/// command of its own, here or in another window, ends what Undo and Redo
/// offered of it everywhere, once the event under way is done: they would
/// look for its folder where it no longer is.
@MainActor
public final class TrashUndo {
    /// What Edit › Undo and Redo name moving a song to the Trash.
    public static let movingName = "Move to Trash"
    /// What Edit › Undo and Redo name putting a song back.
    public static let puttingBackName = "Put Back"

    /// What a song's undo actions are registered with, so they can end.
    private final class Target {}

    /// Every window's, held weakly: a command in one ends the others'
    /// offers of its song.
    private static let windows = NSHashTable<TrashUndo>.weakObjects()

    /// The window's undo manager; nil until its view is shown.
    public weak var undoManager: UndoManager?
    private var targets: [SongID: Target] = [:]

    /// Undo and Redo of a window's moves, offered once ``undoManager`` is
    /// set.
    public init() {
        Self.windows.add(self)
    }

    /// Offers Edit › Undo of `song`'s move to the Trash, just made, which
    /// `putBack` undoes by putting it back.
    public func moved(_ song: SongID, undo putBack: @escaping @MainActor () -> Void) {
        offer(song, named: Self.movingName, opposite: Self.puttingBackName, undo: putBack)
    }

    /// Offers Edit › Undo of putting `song` back, just done, which
    /// `moveAgain` undoes by moving it to the Trash again, unasked.
    public func putBack(_ song: SongID, undo moveAgain: @escaping @MainActor () -> Void) {
        offer(song, named: Self.puttingBackName, opposite: Self.movingName, undo: moveAgain)
    }

    /// Ends every Undo and Redo offered here, as the window's content
    /// goes with the commands they would call.
    public func endAll() {
        for song in targets.keys { end(song) }
    }

    /// Offers `undo` as Edit › Undo `name`. Registered while undoing, it
    /// is Redo of the `opposite` just undone, so it is named for that. A
    /// command, neither undoing nor redoing, first ends every window's
    /// offers of `song`.
    private func offer(
        _ song: SongID, named name: String, opposite: String,
        undo: @escaping @MainActor () -> Void
    ) {
        guard let undoManager else { return }
        if !undoManager.isUndoing, !undoManager.isRedoing {
            for window in Self.windows.allObjects { window.end(song) }
        }
        let target = targets[song] ?? Target()
        targets[song] = target
        undoManager.registerUndo(withTarget: target) { _ in
            MainActor.assumeIsolated { undo() }
        }
        undoManager.setActionName(undoManager.isUndoing ? opposite : name)
    }

    /// Ends what Undo and Redo offered of `song` here, once the event
    /// under way is done; an offer made meanwhile has a target of its own.
    private func end(_ song: SongID) {
        guard let target = targets.removeValue(forKey: song), let undoManager else { return }
        // Not at once: actions removed while an event's group is open
        // leave the group that held them behind, empty, as an Undo that
        // does nothing.
        Task { @MainActor in undoManager.removeAllActions(withTarget: target) }
    }
}
