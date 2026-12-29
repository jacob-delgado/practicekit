import Foundation
import PracticeVocabulary
import SwiftData

/// Each person's pedals, a ``PedalAssignment`` each: a trigger does one
/// action, and an action answers to one trigger, as ``ControllerMap``
/// keeps them. A read never makes a row.
extension Journal {
    /// What each of `person`'s pedals does.
    public func pedals(of person: Person) throws -> ControllerMap {
        try assignments(of: person).reduce(into: ControllerMap()) { map, row in
            guard let action = row.action else { return }
            if let trigger = row.midiTrigger {
                map.map(trigger, to: action)
            } else if let key = row.keyTrigger {
                map.map(key, to: action)
            }
        }
    }

    /// Makes `trigger` do `action` for `person`: what `action` answered
    /// to, and what `trigger` did, go. Throws
    /// ``Failure/personBeingRemoved`` for someone being removed.
    public func assign(_ trigger: MIDITrigger, to action: ControlAction, for person: Person) throws
    {
        try assign(
            action, for: person, replacing: { $0.midiTrigger == trigger },
            with: { PedalAssignment(person: person, action: action, trigger: trigger) })
    }

    /// Makes `key` do `action` for `person`, as a MIDI message's
    /// assignment does.
    public func assign(_ key: KeyTrigger, to action: ControlAction, for person: Person) throws {
        try assign(
            action, for: person, replacing: { $0.keyTrigger == key },
            with: { PedalAssignment(person: person, action: action, key: key) })
    }

    /// Makes `action` answer to no pedal of `person`'s. Throws
    /// ``Failure/personBeingRemoved`` for someone being removed.
    public func unassign(_ action: ControlAction, for person: Person) throws {
        try write {
            try refuseChanges(of: person)
            for row in try assignments(of: person) where row.actionValue == action.rawValue {
                context.delete(row)
            }
        }
    }

    /// Deletes `person`'s row of `action` and the one `sameTrigger`
    /// finds, then inserts the row `made` makes, inside the write, as a
    /// row linked to the person is: the one way a pedal is inserted.
    private func assign(
        _ action: ControlAction, for person: Person,
        replacing sameTrigger: (PedalAssignment) -> Bool,
        with made: () -> PedalAssignment
    ) throws {
        try write {
            try refuseChanges(of: person)
            for row in try assignments(of: person)
            where row.actionValue == action.rawValue || sameTrigger(row) {
                context.delete(row)
            }
            context.insert(made())
        }
    }

    private func assignments(of person: Person) throws -> [PedalAssignment] {
        let personID = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<PedalAssignment>(
                predicate: #Predicate { $0.person.persistentModelID == personID }))
    }
}

/// Everyone else's pedals, besides the person practicing's: whose a
/// press is that does nothing for them, so it can be said, as a pedal
/// set up only for someone else is otherwise silent.
public struct OthersPedals: Equatable, Sendable {
    /// Each other person who set up a pedal, by name, with what theirs
    /// do, in the order they were added.
    private let pedals: [Pedals]

    /// One person's name and what their pedals do.
    private struct Pedals: Equatable, Sendable {
        let name: String
        let map: ControllerMap
    }

    /// No one else's.
    public static let none = OthersPedals(pedals: [])

    private init(pedals: [Pedals]) {
        self.pedals = pedals
    }

    /// `people`'s pedals, each with their name, in their order.
    fileprivate init(_ people: [(name: String, map: ControllerMap)]) {
        pedals = people.map { Pedals(name: $0.name, map: $0.map) }
    }

    /// Who set up `trigger` as a pedal, by name; none when no one did.
    public func owners(of trigger: MIDITrigger) -> [String] {
        pedals.filter { $0.map.action(for: trigger) != nil }.map(\.name)
    }

    /// Who set up `key` as a pedal, by name; none when no one did.
    public func owners(of key: KeyTrigger) -> [String] {
        pedals.filter { $0.map.action(for: key) != nil }.map(\.name)
    }

    /// Whether anyone set up a MIDI pedal, so MIDI is listened to for
    /// its press to be said.
    public var hasMIDIPedals: Bool { pedals.contains { !$0.map.actions.isEmpty } }
}

extension Journal {
    /// The pedals of everyone but `person` and anyone being removed: a
    /// read of each one's, as a household is a few people.
    public func othersPedals(besides person: Person) throws -> OthersPedals {
        let others = try people().filter { $0.id != person.id }
        return OthersPedals(try others.map { (name: $0.name, map: try pedals(of: $0)) })
    }
}
