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

    /// A song's offers: their target, and the undo manager they were
    /// made in, where they end, whatever the window's is by then.
    private struct Offers {
        let target = Target()
        weak var undoManager: UndoManager?
    }

    /// Every window's, held weakly: a command in one ends the others'
    /// offers of its song.
    private static let windows = NSHashTable<TrashUndo>.weakObjects()

    /// The window's undo manager; nil until its view is shown.
    public weak var undoManager: UndoManager?
    private var offers: [SongID: Offers] = [:]

    /// Undo and Redo of a window's moves, offered once ``undoManager`` is
    /// set.
    public init() {
        Self.windows.add(self)
    }

    /// The undo manager doesn't keep a target: what was offered goes with
    /// the window, rather than reach for a target that's gone.
    isolated deinit {
        for offered in offers.values {
            offered.undoManager?.removeAllActions(withTarget: offered.target)
        }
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

    /// Ends what Undo and Redo offered of `song` in every window, for a
    /// command that moved it but offers no Undo of its own, as when the
    /// journal couldn't note the move: they would look for its folder
    /// where it no longer is.
    public func ended(_ song: SongID) {
        for window in Self.windows.allObjects { window.end(song) }
    }

    /// Ends every Undo and Redo offered here, as the window's content
    /// goes with the commands they would call.
    public func endAll() {
        for song in offers.keys { end(song) }
    }

    /// Offers `undo` as Edit › Undo `name`. Registered while undoing, it
    /// is Redo of the `opposite` just undone, so it is named for that. A
    /// command, neither undoing nor redoing, first ends every window's
    /// offers of `song`, whether or not this window can offer its own.
    private func offer(
        _ song: SongID, named name: String, opposite: String,
        undo: @escaping @MainActor () -> Void
    ) {
        if undoManager?.isUndoing != true, undoManager?.isRedoing != true { ended(song) }
        guard let undoManager else { return }
        if let offered = offers[song], offered.undoManager !== undoManager { end(song) }
        let offered = offers[song] ?? Offers(undoManager: undoManager)
        offers[song] = offered
        undoManager.registerUndo(withTarget: offered.target) { _ in
            MainActor.assumeIsolated { undo() }
        }
        undoManager.setActionName(undoManager.isUndoing ? opposite : name)
    }

    /// Ends what Undo and Redo offered of `song` here, in the undo
    /// manager it was offered in, once the event under way is done; an
    /// offer made meanwhile has a target of its own.
    private func end(_ song: SongID) {
        guard let offered = offers.removeValue(forKey: song),
            let undoManager = offered.undoManager
        else { return }
        // Not at once: actions removed while an event's group is open
        // leave the group that held them behind, empty, as an Undo that
        // does nothing.
        Task { @MainActor [target = offered.target] in
            undoManager.removeAllActions(withTarget: target)
        }
    }
}
