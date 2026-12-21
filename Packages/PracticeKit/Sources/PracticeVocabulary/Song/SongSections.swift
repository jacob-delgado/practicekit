import Foundation

/// A named part of a song (Verse, Chorus, Solo) to jump to and loop, the
/// same for everyone who practices the song.
public struct SongSection: Equatable, Sendable, Identifiable {
    /// The identity, stable when the section is renamed or moved: what
    /// history names it by.
    public var id: SectionID
    /// The name shown on the waveform.
    public var name: String
    /// Where it starts, in seconds.
    public var start: Double
    /// Where it ends, in seconds.
    public var end: Double
    /// Whether the person confirmed it; a suggested section is not
    /// confirmed until they say it looks right.
    public var isConfirmed: Bool

    /// A section called `name` from `start` to `end` seconds, a new one
    /// unless `id` names one kept.
    public init(
        id: SectionID = SectionID(), name: String, start: Double, end: Double,
        isConfirmed: Bool = true
    ) {
        self.id = id
        self.name = name
        self.start = min(start, end)
        self.end = max(start, end)
        self.isConfirmed = isConfirmed
    }

    /// The section as a range of seconds.
    public var range: ClosedRange<Double> { start...end }
}

/// A song's sections, ordered by where they start.
public struct SongSections: Equatable, Sendable {
    /// The sections, in song order.
    public private(set) var all: [SongSection] = []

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
}
