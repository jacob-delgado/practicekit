import Foundation
import PracticeVocabulary
import SwiftData

/// The rig a person chose for one of a song's sections, in their setup
/// of it: someone's current choice about the section, not history, kept
/// as the section is retired, as history is, for the section to come
/// back to.
@Model
final class SectionRig {
    /// The identity.
    var id = UUID()
    /// The setup it is part of.
    var setup: SongSetup
    /// The section, one way: a `choice` link (``OneWayLink/Role``), which
    /// keeps the section retired, never deleted, while the rig names it.
    var section: SectionRecord
    /// The rig slot, as a ``RigSlot`` raw value.
    var slotValue = RigSlot.rigA.rawValue

    /// `slot` chosen for `section` in `setup`.
    init(setup: SongSetup, section: SectionRecord, slot: RigSlot) {
        self.setup = setup
        self.section = section
        slotValue = slot.rawValue
    }

    /// The rig slot; nil for one this build doesn't know.
    var slot: RigSlot? { RigSlot(rawValue: slotValue) }
}
