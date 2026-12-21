import Foundation
import PracticeVocabulary

/// The rig each of a song's sections plays with, by the section's
/// identity, and how the rig changes during the song: kept beside the
/// song in `sections.json`, while the journal keeps the sections
/// themselves.
public struct SectionRigs: Equatable, Sendable, Codable {
    /// The rig slot of each section with one (0 for A to 3 for D), by the
    /// section's identity.
    private var slots: [UUID: Int] = [:]
    private var savedRigSwitching: RigSwitching?

    /// How the rig changes during the song.
    public enum RigSwitching: String, Codable, CaseIterable, Sendable {
        /// "Automatically, by section": as the song reaches a section with
        /// a rig.
        case bySection
        /// "With my pedal": only when the person presses a footswitch.
        case withPedal
    }

    private enum CodingKeys: String, CodingKey {
        case slots
        case savedRigSwitching = "rigSwitching"
    }

    /// No section with a rig, switching by section.
    public init() {}

    /// How the rig changes during the song; by section unless the person
    /// chose the pedal.
    public var rigSwitching: RigSwitching {
        get { savedRigSwitching ?? .bySection }
        set { savedRigSwitching = newValue }
    }

    /// The rig `section` plays with; nil leaves the rig as it is.
    public func slot(of section: SongSection.ID) -> Int? {
        slots[section.uuid]
    }

    /// Plays `section` with the rig in `slot`, or with whatever rig is on
    /// when nil.
    public mutating func setSlot(_ slot: Int?, of section: SongSection.ID) {
        slots[section.uuid] = slot
    }

    /// Whether any of `sections` has a rig of its own.
    public func anyRig(in sections: SongSections) -> Bool {
        sections.all.contains { slots[$0.id.uuid] != nil }
    }

    /// The next section of `sections` starting after `seconds` and within
    /// `window` more that switches the rig away from slot `current`, when
    /// rigs switch by section: for "Chorus coming: B, Crunch".
    public func nextRigChange(
        in sections: SongSections, after seconds: Double, within window: Double,
        from current: Int
    ) -> (section: SongSection, slot: Int)? {
        guard rigSwitching == .bySection,
            let next = sections.all.first(where: { $0.start > seconds && slots[$0.id.uuid] != nil }
            ),
            let slot = slots[next.id.uuid], next.start <= seconds + window, slot != current
        else { return nil }
        return (next, slot)
    }

    /// The rig slot the section of `sections` at `seconds` calls for,
    /// when rigs switch by section and it has one.
    public func slot(at seconds: Double, in sections: SongSections) -> Int? {
        guard rigSwitching == .bySection, let section = sections.section(at: seconds) else {
            return nil
        }
        return slots[section.id.uuid]
    }

    /// The file in a song's folder.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "sections.json")
    }

    /// The rigs saved for the song in `songFolder`; none when none were
    /// saved. A damaged file is set aside (``SongFile/read(_:from:decoder:)``).
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SectionRigs {
        try SongFile.read(SectionRigs.self, from: url(in: songFolder)) ?? SectionRigs()
    }

    /// Saves the rigs beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}
