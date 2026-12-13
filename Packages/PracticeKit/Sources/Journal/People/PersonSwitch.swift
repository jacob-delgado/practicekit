import Foundation

/// Who's practicing, and a switch to someone else made as one step, as
/// logging out and in would be: everything that sounds stops, the
/// person's pending changes are saved, what is open for them closes, and
/// all that is kept for a person is built afresh for the one chosen. A
/// switch moves through its stages in order and can't be refused once
/// begun; only a choice can be.
public enum PersonSwitch: Equatable {
    /// No switch under way: `practicing` practices, nil while nobody does.
    case idle(practicing: Person?)
    /// A switch from `from` to `to`, at `stage`.
    case switching(from: Person?, to: Person, at: Stage)

    /// What a switch does, in order.
    public enum Stage: Equatable, Sendable {
        /// Stopping everything that sounds: songs, the rig, what plays
        /// along, a setlist, the metronome and the looper.
        case stopping
        /// Finishing and saving the person's pending changes.
        case saving
        /// Closing what is open for the person and isn't built anew: the
        /// report being made, the song open in a window (it opens again
        /// for the one chosen, from its start) and a pedal being learned.
        case closing
        /// Building all that is kept for a person afresh for the one
        /// chosen: a screen built anew closes its own sheets and stops its
        /// reads still under way.
        case building
    }

    /// Why a choice changed nothing.
    public enum Refusal: Error, Equatable {
        /// A session open in some window, its summary included, holds who's
        /// practicing: what it saves is its person's, so they stay until it
        /// closes.
        case heldBySession
        /// The person chosen is practicing already.
        case alreadyPracticing
        /// A switch is under way.
        case switchUnderWay
    }

    /// `practicing` practices, nil while nobody does.
    public init(practicing: Person?) {
        self = .idle(practicing: practicing)
    }

    /// Who's practicing: during a switch, the person switched from while
    /// their things stop, save and close, then the one chosen, as
    /// everything is built for them.
    public var practicing: Person? {
        switch self {
        case .idle(let practicing): practicing
        case .switching(_, let to, .building): to
        case .switching(let from, _, _): from
        }
    }

    /// Who practices once any switch under way is done.
    public var chosen: Person? {
        switch self {
        case .idle(let practicing): practicing
        case .switching(_, let to, _): to
        }
    }

    /// Chooses `person`, which begins the switch by stopping everything;
    /// refused while a session holds who's practicing (`heldBySession`),
    /// as it is for whoever practices already and during another switch.
    public mutating func choose(_ person: Person, heldBySession: Bool) throws(Refusal) {
        guard case .idle(let practicing) = self else { throw .switchUnderWay }
        guard person != practicing else { throw .alreadyPracticing }
        guard !heldBySession else { throw .heldBySession }
        self = .switching(from: practicing, to: person, at: .stopping)
    }

    /// The stage done: on to the next, or done once all is built for the
    /// person chosen. With no switch under way, nothing changes.
    public mutating func advance() {
        guard case .switching(let from, let to, let stage) = self else { return }
        self =
            switch stage {
            case .stopping: .switching(from: from, to: to, at: .saving)
            case .saving: .switching(from: from, to: to, at: .closing)
            case .closing: .switching(from: from, to: to, at: .building)
            case .building: .idle(practicing: to)
            }
    }
}

/// How a session open in a window holds who's practicing until it closes.
public enum SessionHold: Equatable, Sendable {
    /// The session runs: it is stopped, then its summary closed.
    case running
    /// The session has stopped and its summary shows: it is closed.
    case summaryShowing
}
