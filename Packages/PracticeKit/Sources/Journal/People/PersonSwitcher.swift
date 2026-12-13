import Foundation
import Observation

/// What takes part in a switch of who's practicing: each window, and what
/// the app keeps for the person practicing. Each does a stage only once
/// every one has done the stage before; a part with nothing to do in a
/// stage leaves it to the others.
@MainActor
public protocol PersonSwitchParticipant: AnyObject {
    /// Whether a session is open in it, its summary included, which holds
    /// who's practicing until it closes.
    var holdsWhoIsPracticing: Bool { get }
    /// Ends and saves its session, if one is open, and closes it, summary
    /// and all: the person practicing is being removed, and nobody is left
    /// to rate it.
    func endSessionForRemoval()
    /// Stops everything it sounds.
    func stopForSwitch()
    /// Finishes and saves the person's pending changes, before returning.
    func saveForSwitch()
    /// Closes the person's sheets and their reads still under way.
    func closeForSwitch()
    /// Builds all it keeps for a person afresh for `person`, from nothing
    /// but `person`.
    func build(for person: Person?)
}

extension PersonSwitchParticipant {
    /// No session is ever open in it.
    public var holdsWhoIsPracticing: Bool { false }
    /// No session is ever open in it.
    public func endSessionForRemoval() {}
    /// Nothing sounds.
    public func stopForSwitch() {}
    /// Nothing waits to be saved.
    public func saveForSwitch() {}
    /// Nothing is open.
    public func closeForSwitch() {}
    /// Nothing is kept for a person.
    public func build(for person: Person?) {}
}

/// Who's practicing in the app, and switching to someone else as one
/// step (``PersonSwitch``): everything stops, then saves, then closes, in
/// every part that takes part, before all is built for the person chosen.
/// The one writer of who's practicing.
@MainActor
@Observable
public final class PersonSwitcher {
    /// Where the switch is.
    public private(set) var state: PersonSwitch
    /// Who's practicing: during a switch, the person switched from until
    /// everything is built for the one chosen, as it's built.
    public private(set) var person: Person?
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
        self.person = person
        state = PersonSwitch(practicing: person?.id)
    }

    /// Whether a session open in any part holds who's practicing.
    public var isHeld: Bool {
        parts.contains { $0.holdsWhoIsPracticing }
    }

    /// `participant` takes part in every switch from now on, until it
    /// leaves or goes, built for whoever practices now as it joins;
    /// joining again changes nothing.
    public func join(_ participant: some PersonSwitchParticipant) {
        let id = ObjectIdentifier(participant)
        participants.removeAll { $0.part == nil }
        guard !participants.contains(where: { $0.id == id }) else { return }
        participants.append(Participant(part: participant, id: id))
        participant.build(for: person)
    }

    /// `participant` takes no more part.
    public func leave(_ participant: some PersonSwitchParticipant) {
        let id = ObjectIdentifier(participant)
        participants.removeAll { $0.id == id || $0.part == nil }
    }

    /// Switches to `person` as one step, over every part taking part now:
    /// all stop, all save, all close, then all build for `person`, who
    /// practices from then on. Refused, touching nothing, while a session
    /// is open in any part, for whoever practices already, and during
    /// another switch, as when a part chooses someone mid-switch.
    public func choose(_ person: Person) throws(PersonSwitch.Refusal) {
        try state.choose(person.id, sessionOpen: isHeld)
        let parts = parts
        for part in parts { part.stopForSwitch() }
        try state.stopped()
        for part in parts { part.saveForSwitch() }
        try state.saved()
        for part in parts { part.closeForSwitch() }
        try state.closed()
        self.person = person
        for part in parts { part.build(for: person) }
        try state.built()
    }

    /// Ends the session open in every part, as the person practicing is
    /// being removed: who's practicing is held no more.
    public func endSessionsForRemoval() {
        for part in parts { part.endSessionForRemoval() }
    }

    private var parts: [any PersonSwitchParticipant] {
        participants.compactMap(\.part)
    }
}
