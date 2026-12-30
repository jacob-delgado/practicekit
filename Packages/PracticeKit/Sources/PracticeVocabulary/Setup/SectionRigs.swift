/// The rig each of a song's sections plays with, by the section's
/// identity, and how the rig changes during the song: a person's own,
/// in their setup of the song, while the song keeps the sections
/// themselves.
public struct SectionRigs: Equatable, Sendable {
    /// The rig slot of each section with one, by the section's identity.
    public private(set) var slots: [SectionID: RigSlot] = [:]
    /// How the rig changes during the song.
    public var rigSwitching = RigSwitching.bySection

    /// How the rig changes during the song.
    public enum RigSwitching: String, Codable, CaseIterable, Sendable {
        /// "Automatically, by section": as the song reaches a section with
        /// a rig.
        case bySection
        /// "With my pedal": only when the person presses a footswitch.
        case withPedal
    }

    /// No section with a rig, switching by section.
    public init() {}

    /// Each section in `slots` playing with its rig, the rig changing as
    /// `rigSwitching` says.
    public init(slots: [SectionID: RigSlot], rigSwitching: RigSwitching = .bySection) {
        self.slots = slots
        self.rigSwitching = rigSwitching
    }

    /// The rig `section` plays with; nil leaves the rig as it is.
    public func slot(of section: SectionID) -> RigSlot? {
        slots[section]
    }

    /// Plays `section` with the rig in `slot`, or with whatever rig is on
    /// when nil.
    public mutating func setSlot(_ slot: RigSlot?, of section: SectionID) {
        slots[section] = slot
    }

    /// Whether any of `sections` has a rig of its own.
    public func anyRig(in sections: SongSections) -> Bool {
        sections.all.contains { slots[$0.id] != nil }
    }

    /// The section of `sections` whose rig plays next, and its slot: the
    /// first change after `seconds`, within `window` more, of the rig
    /// ``slot(at:in:)`` calls for, away from slot `current`, when rigs
    /// switch by section; at a section's start, or at a part's end, the
    /// rig around it coming back: for "Chorus coming: B, Crunch". Nothing
    /// is said coming that doesn't play.
    public func nextRigChange(
        in sections: SongSections, after seconds: Double, within window: Double,
        from current: RigSlot?
    ) -> (section: SongSection, slot: RigSlot)? {
        guard rigSwitching == .bySection else { return nil }
        let edges = Set(sections.all.flatMap { [$0.start, $0.end] })
            .filter { $0 > seconds && $0 <= seconds + window }
        for edge in edges.sorted() {
            guard let playing = rig(at: edge, in: sections) else { continue }
            if playing.slot != current { return playing }
        }
        return nil
    }

    /// The rig slot the section of `sections` playing at `seconds` calls
    /// for, when rigs switch by section: its own, or where it keeps the
    /// rig that's on, as a part marked inside a chorus does by default,
    /// the rig of the section around it, so nothing switches mid-phrase.
    /// The innermost with a rig plays it, the person's or a suggestion
    /// alike (``SongSections/holding(_:)``), so a rig set on a suggestion
    /// inside a section of theirs plays, as it is said coming.
    public func slot(at seconds: Double, in sections: SongSections) -> RigSlot? {
        guard rigSwitching == .bySection else { return nil }
        return rig(at: seconds, in: sections)?.slot
    }

    /// The innermost section of `sections` at `seconds` with a rig, and
    /// its rig.
    private func rig(
        at seconds: Double, in sections: SongSections
    ) -> (section: SongSection, slot: RigSlot)? {
        sections.holding(seconds).lazy.compactMap { section in
            slots[section.id].map { (section, $0) }
        }.first
    }
}

/// One of the four rigs the Play window keeps, A to D, that a section
/// plays with. Its raw value is the journal's.
public enum RigSlot: Int, Codable, CaseIterable, Sendable {
    /// Rig A.
    case rigA
    /// Rig B.
    case rigB
    /// Rig C.
    case rigC
    /// Rig D.
    case rigD

    /// Its letter: "A" to "D".
    public var name: String {
        switch self {
        case .rigA: "A"
        case .rigB: "B"
        case .rigC: "C"
        case .rigD: "D"
        }
    }
}
