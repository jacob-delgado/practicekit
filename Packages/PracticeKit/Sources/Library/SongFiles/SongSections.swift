import Foundation

/// A named part of a song (Verse, Chorus, Solo) to jump to and loop.
public struct SongSection: Equatable, Sendable, Codable, Identifiable {
    /// The identity, stable when the section is renamed or moved.
    public var id = UUID()
    /// The name shown on the waveform.
    public var name: String
    /// Where it starts, in seconds.
    public var start: Double
    /// Where it ends, in seconds.
    public var end: Double
    /// Whether the person confirmed it; a suggested section is not
    /// confirmed until they say it looks right.
    public var isConfirmed: Bool
    /// The rig to play it with (0 for A to 3 for D); nil leaves the rig as
    /// it is.
    public var rigSlot: Int?

    /// A section called `name` from `start` to `end` seconds.
    public init(name: String, start: Double, end: Double, isConfirmed: Bool = true) {
        self.name = name
        self.start = min(start, end)
        self.end = max(start, end)
        self.isConfirmed = isConfirmed
    }

    /// The section as a range of seconds.
    public var range: ClosedRange<Double> { start...end }
}

/// A song's sections, kept beside it in `sections.json` and ordered by
/// where they start.
public struct SongSections: Equatable, Sendable, Codable {
    /// The sections, in song order.
    public private(set) var all: [SongSection] = []
    private var savedRigSwitching: RigSwitching?

    /// How the rig changes during the song.
    public enum RigSwitching: String, Codable, CaseIterable, Sendable {
        /// "Automatically, by section": as the song reaches a section with
        /// a rig.
        case bySection
        /// "With my pedal": only when the person presses a footswitch.
        case withPedal
    }

    /// How the rig changes during the song; by section unless the person
    /// chose the pedal.
    public var rigSwitching: RigSwitching {
        get { savedRigSwitching ?? .bySection }
        set { savedRigSwitching = newValue }
    }

    private enum CodingKeys: String, CodingKey {
        case all
        case savedRigSwitching = "rigSwitching"
    }

    /// The next section starting after `seconds` and within `window` more
    /// that switches the rig away from slot `current`, when rigs switch by
    /// section: for "Chorus coming: B, Crunch".
    public func nextRigChange(
        after seconds: Double, within window: Double, from current: Int
    )
        -> SongSection?
    {
        guard rigSwitching == .bySection,
            let next = all.first(where: { $0.start > seconds && $0.rigSlot != nil }),
            next.start <= seconds + window, next.rigSlot != current
        else { return nil }
        return next
    }

    /// The rig slot the section at `seconds` calls for, when rigs switch by
    /// section and it has one.
    public func rigSlot(at seconds: Double) -> Int? {
        rigSwitching == .bySection ? section(at: seconds)?.rigSlot : nil
    }

    /// No sections.
    public init() {}

    /// The given sections, put in song order.
    public init(_ sections: [SongSection]) {
        all = sections.sorted { $0.start < $1.start }
    }

    /// The section playing at `seconds`, if any.
    public func section(at seconds: Double) -> SongSection? {
        all.last { $0.range.contains(seconds) }
    }

    /// The section `loop` spans: one it holds whole, reaching past each
    /// edge by no more than `leeway` seconds, as a player loops from a beat
    /// early to catch a pickup, or a bar late to land. Looping a section
    /// sets the loop to it exactly. The closest fit first, and a confirmed
    /// section before a suggestion over the same stretch, as one saved
    /// from a suggestion's loop is.
    public func section(spanning loop: ClosedRange<Double>, leeway: Double) -> SongSection? {
        let reach = -0.01...(leeway + 0.01)
        let fits = all.compactMap { section -> (section: SongSection, overhang: Double)? in
            let early = section.start - loop.lowerBound
            let late = loop.upperBound - section.end
            guard reach.contains(early), reach.contains(late) else { return nil }
            return (section, max(early, 0) + max(late, 0))
        }
        return fits.min {
            ($0.overhang, $0.section.isConfirmed ? 0 : 1) < (
                $1.overhang, $1.section.isConfirmed ? 0 : 1
            )
        }?.section
    }

    /// Adds `section`, keeping song order.
    public mutating func add(_ section: SongSection) {
        all.append(section)
        all.sort { $0.start < $1.start }
    }

    /// Replaces the section with the same identity.
    public mutating func update(_ section: SongSection) {
        guard let index = all.firstIndex(where: { $0.id == section.id }) else { return }
        all[index] = section
        all.sort { $0.start < $1.start }
    }

    /// Removes the section `id`.
    public mutating func remove(_ id: SongSection.ID) {
        all.removeAll { $0.id == id }
    }

    /// The file in a song's folder.
    public static func url(in songFolder: URL) -> URL {
        songFolder.appending(path: "sections.json")
    }

    /// The sections saved for the song in `songFolder`; none when none were
    /// saved. A damaged file is set aside (``SongFile/read(_:from:decoder:)``).
    public static func load(from songFolder: URL) throws(SongFile.Failure) -> SongSections {
        try SongFile.read(SongSections.self, from: url(in: songFolder)) ?? SongSections()
    }

    /// The sections saved for the song in `songFolder`, for a list of songs:
    /// none when none were saved or they can't be read.
    public static func peek(from songFolder: URL) -> SongSections {
        SongFile.peek(SongSections.self, from: url(in: songFolder)) ?? SongSections()
    }

    /// Saves the sections beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}
