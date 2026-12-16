import Foundation

/// Why the app's journal isn't open, as the journal screen says.
public enum JournalProblem: Error, Equatable, Sendable {
    /// Another copy of PracticeKit holds the journal's lock
    /// (``JournalLock``): two copies would each show history the other
    /// changed.
    case openElsewhere
    /// The journal couldn't be opened, for `failure`.
    case notOpened(Journal.OpenFailure)
    /// A save failed, so the journal closed (``Journal/Failure/closed``):
    /// for what stands in the way of its folder, if anything does
    /// (``Journal/whyUnavailable(in:)``).
    case saveFailed(Journal.Unavailability?)
}

/// Whether the app has its journal open: one for the whole app, which
/// every window, Settings and the menu bar work on, and the state each
/// event moves it to. `Opened` is what one open journal holds.
public enum JournalState<Opened> {
    /// Open, with all that belongs to that opening.
    case open(Opened)
    /// Not open, for `problem`; Try Again may open it.
    case unavailable(JournalProblem)
    /// There is nowhere to keep a journal: the app has no folder of its
    /// own. Nothing opens it.
    case noLocation

    /// The state at launch: what `open` comes to for the journal in
    /// `folder`, or ``noLocation`` without one.
    public static func launch(
        in folder: URL?, opening open: (URL) -> Result<Opened, JournalProblem>
    ) -> Self {
        guard let folder else { return .noLocation }
        return state(after: open(folder))
    }

    /// The open journal closed, as a failed save closes it, `because` of
    /// what stands in the way of its folder, if anything does: unavailable
    /// until Try Again. Any other state stays as it is.
    public func journalClosed(because unavailability: Journal.Unavailability?) -> Self {
        guard case .open = self else { return self }
        return .unavailable(.saveFailed(unavailability))
    }

    /// Try Again: an unavailable journal opened once more, by `open`. Any
    /// other state stays as it is, without opening.
    public func tryAgain(opening open: () -> Result<Opened, JournalProblem>) -> Self {
        guard case .unavailable = self else { return self }
        return Self.state(after: open())
    }

    /// The journal opened afresh by `open`, open or not, as when the
    /// library changes. Without a location, nothing opens.
    public func reopened(by open: () -> Result<Opened, JournalProblem>) -> Self {
        if case .noLocation = self { return self }
        return Self.state(after: open())
    }

    /// What one open journal holds, while it is open.
    public var opened: Opened? {
        if case .open(let opened) = self { opened } else { nil }
    }

    private static func state(after result: Result<Opened, JournalProblem>) -> Self {
        switch result {
        case .success(let opened): .open(opened)
        case .failure(let problem): .unavailable(problem)
        }
    }
}

extension JournalState: Equatable where Opened: Equatable {}
extension JournalState: Sendable where Opened: Sendable {}
