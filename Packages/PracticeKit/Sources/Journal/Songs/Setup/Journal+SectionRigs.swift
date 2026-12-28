import Foundation
import PracticeVocabulary
import SwiftData

/// The rig each person chose for each of a song's sections, as
/// ``SectionRig`` rows in their setup of it, and how their rig changes
/// during the song: one write for a section's rig, one for how rigs
/// switch, each leaving the rest of the setup. A section's rigs are kept
/// as it is retired, read past while it is, and read again once it comes
/// back (``setSections(_:of:leeway:at:)``).
extension Journal {
    /// The rigs `person` chose for `song`'s sections, and how their rig
    /// changes: none, switching by section, where they chose nothing. A
    /// retired section's rig isn't one of them.
    public func sectionRigs(of song: SongID, for person: Person) throws -> SectionRigs {
        guard let setup = try existingSetup(of: song, for: person) else { return SectionRigs() }
        let slots = Dictionary(
            (setup.sectionRigs ?? []).filter { $0.section.retiredAt == nil }.compactMap { rig in
                rig.slot.map { (rig.section.sectionID, $0) }
            },
            uniquingKeysWith: { first, _ in first })
        return SectionRigs(slots: slots, rigSwitching: setup.rigSwitching)
    }

    /// Plays `section` of `song` with the rig in `slot` for `person`, or
    /// with whatever rig is on when nil. Throws ``Failure/songUnknown``
    /// for a song not ready, ``Failure/sectionUnknown`` for a section
    /// that isn't one of the song's now, and
    /// ``Failure/personBeingRemoved`` for someone being removed.
    public func setRig(
        _ slot: RigSlot?, of section: SectionID, ofSong song: SongID, for person: Person
    ) throws {
        try write {
            if slot == nil, try existingSetup(of: song, for: person) == nil { return }
            // Every fetch before the setup's insert: on macOS 27.0.x a
            // fetch in a write drops a row's links to the write's inserts
            // (the Journal guide, *Writes and reads*).
            guard let record = try sectionRecord(section, of: try record(of: song)),
                record.retiredAt == nil
            else { throw Failure.sectionUnknown }
            keep(slot, for: record, in: try setup(of: song, for: person))
        }
    }

    /// Keeps how `person`'s rig changes during `song`: by section, or
    /// with their pedal. Throws ``Failure/songUnknown`` for a song not
    /// ready, and ``Failure/personBeingRemoved`` for someone being
    /// removed.
    public func setRigSwitching(
        _ switching: SectionRigs.RigSwitching, of song: SongID, for person: Person
    ) throws {
        try write {
            try setup(of: song, for: person).rigSwitching = switching
        }
    }

    /// Keeps `slot` as `setup`'s rig for `section`: its row found or
    /// made, or deleted for none.
    private func keep(_ slot: RigSlot?, for section: SectionRecord, in setup: SongSetup) {
        let rows = setup.sectionRigs ?? []
        let sectionID = section.persistentModelID
        let row = rows.first { $0.section.persistentModelID == sectionID }
        switch (row, slot) {
        case (let row?, let slot?):
            row.slotValue = slot.rawValue
        case (let row?, nil):
            context.delete(row)
            // Through the setup's own setter, as its strips are.
            setup.sectionRigs = rows.filter { $0 !== row }
        case (nil, let slot?):
            let row = SectionRig(setup: setup, section: section, slot: slot)
            context.insert(row)
            setup.sectionRigs = rows + [row]
        case (nil, nil):
            break
        }
    }
}
