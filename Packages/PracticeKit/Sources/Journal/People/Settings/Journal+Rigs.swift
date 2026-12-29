import Foundation
import PracticeVocabulary
import SwiftData

/// Each person's four rigs, A to D, kept as a ``SavedRig`` each: none
/// while they play the starters, and all four from their first change,
/// each change writing only the settings it changed, so two windows'
/// changes to one rig are both kept. A read never makes a row.
extension Journal {
    /// `person`'s rigs, A to D: the starters while they have changed none.
    public func rigs(of person: Person) throws -> [Rig] {
        let kept = try savedRigs(of: person)
        return RigSlot.allCases.map { slot in
            kept.first { $0.slot == slot }?.rig ?? Rig.starters[slot.rawValue]
        }
    }

    /// Writes `edit`'s changed settings to `person`'s rig in `slot`, and
    /// no other: the first change keeps all four, the others as the
    /// starters. Throws ``Failure/personBeingRemoved`` for someone being
    /// removed.
    public func updateRig(in slot: RigSlot, of person: Person, with edit: RigEdit) throws {
        try write {
            try refuseChanges(of: person)
            let row = try savedRig(in: slot, of: person)
            row.keep(edit.applied(to: row.rig))
        }
    }

    /// `person`'s rig in `slot`, found, or made with the other three
    /// from the starters: the one way a rig is inserted. Called inside a
    /// write; nothing is fetched after the inserts (27.0.x drops a link
    /// to a row inserted in the write, *Writes and reads*).
    private func savedRig(in slot: RigSlot, of person: Person) throws -> SavedRig {
        let kept = try savedRigs(of: person)
        if let row = kept.first(where: { $0.slot == slot }) { return row }
        let made = RigSlot.allCases.map { each in
            SavedRig(person: person, slot: each, rig: Rig.starters[each.rawValue])
        }
        made.forEach(context.insert)
        return made[slot.rawValue]
    }

    private func savedRigs(of person: Person) throws -> [SavedRig] {
        let personID = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<SavedRig>(
                predicate: #Predicate { $0.person.persistentModelID == personID }))
    }
}
