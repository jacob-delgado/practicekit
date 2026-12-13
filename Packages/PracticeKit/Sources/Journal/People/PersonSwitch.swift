import Foundation

/// Who's practicing, and a switch to someone else made as one step, as
/// logging out and in would be: everything that sounds stops, the
/// person's pending changes are saved, their sheets and reads close, and
/// all that is kept for a person is built afresh for the one chosen. The
/// app carries out each stage and says when it's done.
public enum PersonSwitch: Equatable, Sendable {
    /// No switch under way: `practicing` practices, nil while nobody does.
    case idle(practicing: UUID?)
    /// A switch from `from` to `to`, at `stage`.
    case switching(from: UUID?, to: UUID, at: Stage)

    /// What a switch does, in order.
    public enum Stage: Equatable, Sendable {
        /// Stopping everything that sounds: songs, the rig, what plays
        /// along, a setlist, the metronome and the looper.
        case stopping
        /// Finishing and saving the person's pending changes.
        case saving
        /// Closing the person's sheets and their reads still under way.
        case closing
        /// Building all that is kept for a person afresh for the one chosen.
        case building
    }

    /// Why a choice or a stage changed nothing.
    public enum Refusal: Error, Equatable {
        /// A session is open in some window, its summary included: what it
        /// saves is its person's, so who's practicing stays until it closes.
        case sessionOpen
        /// The person chosen is practicing already.
        case alreadyPracticing
        /// A switch is under way.
        case switchUnderWay
        /// A stage was said done that the switch isn't at, or with no
        /// switch under way.
        case outOfTurn
    }

    /// `practicing` practices, nil while nobody does.
    public init(practicing: UUID?) {
        self = .idle(practicing: practicing)
    }

    /// Who's practicing: during a switch, the person switched from while
    /// their things stop, save and close, then the one chosen, as
    /// everything is built for them.
    public var practicing: UUID? {
        switch self {
        case .idle(let practicing): practicing
        case .switching(_, let to, .building): to
        case .switching(let from, _, _): from
        }
    }

    /// Whether a switch is under way.
    public var isSwitching: Bool {
        if case .switching = self { true } else { false }
    }

    /// Chooses `person`, which begins the switch by stopping everything;
    /// refused while a session is open, as it is for whoever practices
    /// already and during another switch.
    public mutating func choose(_ person: UUID, sessionOpen: Bool) throws(Refusal) {
        guard case .idle(let practicing) = self else { throw .switchUnderWay }
        guard person != practicing else { throw .alreadyPracticing }
        guard !sessionOpen else { throw .sessionOpen }
        self = .switching(from: practicing, to: person, at: .stopping)
    }

    /// Everything stopped: on to saving.
    public mutating func stopped() throws(Refusal) {
        try advance(from: .stopping, to: .saving)
    }

    /// The pending changes saved: on to closing.
    public mutating func saved() throws(Refusal) {
        try advance(from: .saving, to: .closing)
    }

    /// The sheets and reads closed: on to building.
    public mutating func closed() throws(Refusal) {
        try advance(from: .closing, to: .building)
    }

    /// Everything built for the person chosen, who practices on.
    public mutating func built() throws(Refusal) {
        guard case .switching(_, let chosen, .building) = self else { throw .outOfTurn }
        self = .idle(practicing: chosen)
    }

    private mutating func advance(from done: Stage, to next: Stage) throws(Refusal) {
        guard case .switching(let from, let to, done) = self else { throw .outOfTurn }
        self = .switching(from: from, to: to, at: next)
    }
}
