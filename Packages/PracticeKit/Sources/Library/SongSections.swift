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

    /// The sections saved for the song in `songFolder`; none when there is
    /// no file or it cannot be read.
    public static func load(from songFolder: URL) -> SongSections {
        guard let data = try? Data(contentsOf: url(in: songFolder)),
            let sections = try? JSONDecoder().decode(SongSections.self, from: data)
        else { return SongSections() }
        return sections
    }

    /// Saves the sections beside the song, replacing the file atomically.
    public func save(to songFolder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: Self.url(in: songFolder), options: .atomic)
    }
}
