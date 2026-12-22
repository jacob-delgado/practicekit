import Foundation

/// Edit › Undo and Redo a model offers on its window's undo manager, for
/// as long as its view shows. Nothing is offered before the view opens
/// it or once the view has closed it, as work that finishes after would
/// change what no one sees. What was offered goes with the model, as the
/// undo manager keeps whatever it calls unretained, and Undo would call
/// into a model that's gone. No offer holds the undo manager, which
/// holds the offers: they would keep each other alive.
@MainActor
public final class UndoOffers {
    /// What the actions are registered with, so they can end.
    private final class Target {}

    /// What the offers made now are registered with: a new one once
    /// ``end()`` has handed the last to the removal it waits for.
    private var target = Target()
    /// The window's undo manager, while the view shows.
    private weak var undoManager: UndoManager?
    /// Whether the view shows: offers are made only then.
    public private(set) var isOpen = false

    /// Offers nothing until ``open(on:)``.
    public init() {}

    /// Offers on `undoManager`, the window's, as the view shows; what was
    /// offered on another one ends.
    public func open(on undoManager: UndoManager?) {
        if undoManager !== self.undoManager {
            self.undoManager?.removeAllActions(withTarget: target)
        }
        self.undoManager = undoManager
        isOpen = true
    }

    /// Ends every offer and offers nothing more, as the view goes.
    public func close() {
        undoManager?.removeAllActions(withTarget: target)
        undoManager = nil
        isOpen = false
    }

    /// Whether Edit › Undo or Redo is under way: an offer made now is
    /// the opposite step.
    public var isStepping: Bool {
        undoManager.map { $0.isUndoing || $0.isRedoing } ?? false
    }

    /// Offers `undo` as Edit › Undo `name`, or, made while undoing, as
    /// Redo `name`; nothing while the view doesn't show. `undo` holds its
    /// model weakly.
    public func offer(_ name: String, undo: @escaping @MainActor () -> Void) {
        guard isOpen, let undoManager else { return }
        undoManager.registerUndo(withTarget: target) { _ in
            MainActor.assumeIsolated { undo() }
        }
        undoManager.setActionName(name)
    }

    /// Ends every offer at once, for a new one in their place. Never
    /// while undoing: see ``end()``.
    public func withdraw() {
        undoManager?.removeAllActions(withTarget: target)
    }

    /// Ends every offer once the event under way is done, as a change
    /// they couldn't step back past does; one made meanwhile has a target
    /// of its own, and stays. Not at once: actions removed while an
    /// event's group is open leave the group behind, empty, as an Undo
    /// that does nothing.
    public func end() {
        guard let undoManager else { return }
        let ending = target
        target = Target()
        Task { @MainActor in undoManager.removeAllActions(withTarget: ending) }
    }

    isolated deinit {
        undoManager?.removeAllActions(withTarget: target)
    }
}
