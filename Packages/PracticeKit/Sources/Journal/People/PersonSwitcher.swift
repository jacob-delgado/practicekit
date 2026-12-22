import Foundation
import Observation

/// What takes part in a switch of who's practicing: each window, and what
/// the app keeps for the person practicing (the metronome, the pedals).
///
/// Every part decides every stage (``take(_:toward:)`` has no default), so
/// a stage added later reaches each one. A stage is done synchronously, on
/// the main actor, before the call returns: it never posts a notification,
/// runs a modal or begins work that ends later, so nothing can start or
/// choose someone mid-switch. A part is held weakly: whoever joins it
/// keeps it.
@MainActor
public protocol PersonSwitchParticipant: AnyObject {
    /// How a session open in it, its summary included, holds who's
    /// practicing until it closes; nil with none open.
    var hold: SessionHold? { get }
    /// Brings its session forward, as it holds who's practicing.
    func showSession()
    /// Ends and saves its session, if one is open, and closes it, summary
    /// and all: the person practicing is being removed, and nobody is left
    /// to rate it.
    func endSessionForRemoval()
    /// Does `stage` of a switch toward `person`: stops all it sounds,
    /// saves the person's pending changes, closes their sheets and reads,
    /// or builds all it keeps for a person afresh for `person`, from
    /// nothing but `person`. Joining, it builds for whoever practices.
    func take(_ stage: PersonSwitch.Stage, toward person: Person?)
}

extension PersonSwitchParticipant {
    /// No session is ever open in it.
    public var hold: SessionHold? { nil }
    /// No session is ever open in it.
    public func showSession() {}
    /// No session is ever open in it.
    public func endSessionForRemoval() {}
}

/// Who's practicing in the app, and switching to someone else as one
/// step (``PersonSwitch``): every part that joined takes each stage in
/// turn, all stopping before any saves, all saving before any closes, and
/// all closing before any builds for the person chosen. The one writer of
/// who's practicing.
@MainActor
@Observable
public final class PersonSwitcher {
    /// Where the switch is, and who practices.
    private var state: PersonSwitch
    /// The parts that take part, in the order they joined; a part that has
    /// gone takes no more part. Watched, so whether a session holds who's
    /// practicing is read again as a window joins.
    private var participants: [Participant] = []

    private struct Participant {
        weak var part: (any PersonSwitchParticipant)?
        let id: ObjectIdentifier
    }

    /// `person` practicing, nil while nobody does.
    public init(practicing person: Person?) {
        state = PersonSwitch(practicing: person)
    }

    /// Who's practicing: during a switch, the person switched from until
    /// everything is built for the one chosen, as it's built.
    public var person: Person? { state.practicing }

    /// How a session open in any part holds who's practicing: running
    /// while one runs anywhere, else by a summary showing; nil with none.
    public var hold: SessionHold? {
        let holds = parts.compactMap(\.hold)
        return holds.contains(.running) ? .running : holds.first
    }

    /// Brings forward the session that holds who's practicing: one that
    /// runs before one whose summary shows.
    public func showSession() {
        let holding = parts.filter { $0.hold != nil }
        (holding.first { $0.hold == .running } ?? holding.first)?.showSession()
    }

    /// `participant` takes part in every switch from now on, until it
    /// leaves or goes, built as it joins for whoever practices once any
    /// switch under way is done; joining again changes nothing.
    public func join(_ participant: some PersonSwitchParticipant) {
        let id = ObjectIdentifier(participant)
        guard !participants.contains(where: { $0.id == id && $0.part != nil }) else { return }
        participants =
            participants.filter { $0.part != nil } + [Participant(part: participant, id: id)]
        participant.take(.building, toward: state.chosen)
    }

    /// `participant` takes no more part.
    public func leave(_ participant: some PersonSwitchParticipant) {
        let id = ObjectIdentifier(participant)
        let goes = { (joined: Participant) in joined.id == id || joined.part == nil }
        // Only a change is written: every write is read again by whoever
        // watches the hold, as each window's person menu does.
        if participants.contains(where: goes) { participants.removeAll(where: goes) }
    }

    /// Switches to `person` as one step over every part taking part now,
    /// each taking every stage the machine moves through, until `person`
    /// practices. Refused, touching nothing, while a session is open in any
    /// part, for whoever practices already, and during another switch, as
    /// when a part chooses someone mid-switch.
    public func choose(_ person: Person) throws(PersonSwitch.Refusal) {
        try state.choose(person, heldBySession: hold != nil)
        let parts = parts
        while case .switching(_, let chosen, let stage) = state {
            for part in parts { part.take(stage, toward: chosen) }
            state.advance()
        }
    }

    /// Ends the session open in every part, as the person practicing is
    /// being removed: who's practicing is held no more.
    public func endSessionsForRemoval() {
        for part in parts { part.endSessionForRemoval() }
    }

    /// Begins `person`'s removal, `removal`, once nothing of theirs runs:
    /// when they practice, their sessions end and `switchTo` chooses
    /// `next`, so every part stops, saves and closes for them before any
    /// of their rows go, and no screen of theirs reads on as they do.
    /// `removal` runs only once `next` practices: with no one to hand over
    /// to, or the switch refused, nothing is removed. Someone not
    /// practicing is removed at once. Returns whether `removal` ran.
    @discardableResult
    public func remove(
        _ person: Person, handingOverTo next: Person?, choosing switchTo: (Person) -> Void,
        by removal: () throws -> Void
    ) rethrows -> Bool {
        if self.person?.id == person.id {
            endSessionsForRemoval()
            guard let next else { return false }
            switchTo(next)
            guard self.person?.id == next.id else { return false }
        }
        try removal()
        return true
    }

    private var parts: [any PersonSwitchParticipant] {
        participants.compactMap(\.part)
    }
}
