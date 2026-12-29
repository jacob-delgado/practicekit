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
