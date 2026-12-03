import Library

/// Editing a song's sections: names, confirming suggestions, removing, and
/// the rig each one plays with.
extension PlayerModel {
    func rename(_ section: SongSection, to name: String) {
        var renamed = section
        renamed.name = name
        renamed.isConfirmed = true
        changeSections { $0.update(renamed) }
    }

    /// The person says a suggested section is right.
    func confirm(_ section: SongSection) {
        var confirmed = section
        confirmed.isConfirmed = true
        changeSections { $0.update(confirmed) }
    }

    func remove(_ section: SongSection) {
        changeSections { $0.remove(section.id) }
    }

    /// Plays `section` with the rig in `slot` (0 for A to 3 for D), or with
    /// whatever rig is on when nil.
    func setRig(_ slot: Int?, for section: SongSection) {
        var changed = section
        changed.rigSlot = slot
        changeSections { $0.update(changed) }
    }

    /// Whether the rig follows the song's sections or a footswitch.
    var rigSwitching: SongSections.RigSwitching {
        get { sections.rigSwitching }
        set { changeSections { $0.rigSwitching = newValue } }
    }

    /// The rig the section playing calls for, when rigs follow sections.
    var sectionRigSlot: Int? { sections.rigSlot(at: positionSeconds) }
}
