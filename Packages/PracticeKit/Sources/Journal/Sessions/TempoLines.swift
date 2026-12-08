import Foundation

/// The tempo held for clean runs in a row each day: each song's, for runs
/// of the whole song, and each of its sections', counted apart.
public struct HeldTempoLines: Equatable, Sendable {
    /// Each song's line, by song path, oldest day first.
    public let songs: [String: [DayTempo]]
    /// Each song's sections with a line, by song path, in the order their
    /// lines start.
    public let sections: [String: [SectionTempos]]

    /// Each song's line, and each of its sections', by song path.
    public init(songs: [String: [DayTempo]], sections: [String: [SectionTempos]]) {
        self.songs = songs
        self.sections = sections
    }

    /// Every line with a day from `firstDay` on, and those days: song by
    /// song, the song with the latest day first (by path on a tie), each
    /// song's whole line before its sections'.
    public func lines(from firstDay: Date) -> [(line: TempoLine, days: [DayTempo])] {
        func from(_ days: [DayTempo]) -> [DayTempo] { days.filter { $0.day >= firstDay } }
        let paths = Set(songs.keys).union(sections.keys)
        let bySong = paths.map { path in
            let whole = [(TempoLine(songPath: path, sectionID: nil), from(songs[path] ?? []))]
            let parts = (sections[path] ?? []).map {
                (TempoLine(songPath: path, sectionID: $0.id), from($0.days))
            }
            return (path, (whole + parts).filter { !$0.1.isEmpty })
        }
        .filter { !$0.1.isEmpty }
        let latest = { (lines: [(TempoLine, [DayTempo])]) in
            lines.compactMap(\.1.last?.day).max() ?? .distantPast
        }
        return bySong.sorted { (latest($0.1), $1.0) > (latest($1.1), $0.0) }
            .flatMap(\.1).map { (line: $0.0, days: $0.1) }
    }

    /// The name of `line`'s section, as it was when last held; nil for a
    /// song's whole line, or a section without a line.
    public func name(of line: TempoLine) -> String? {
        sections[line.songPath]?.first { $0.id == line.sectionID }?.name
    }

    /// Collects the best tempo held each day, line by line.
    struct Builder {
        private var songs: [String: [Date: Int]] = [:]
        private var sections: [String: [String: [Date: Int]]] = [:]
        private var names: [TempoLine: String] = [:]

        /// `bpm` was held on `day` over `coverage` of `song`; a section is
        /// named as it was in the latest held.
        mutating func hold(_ bpm: Int, on day: Date, over coverage: RepCoverage, of song: String) {
            switch coverage {
            case .wholeSong:
                songs[song, default: [:]][day] = max(songs[song]?[day] ?? bpm, bpm)
            case .section(let id, let name):
                let best = sections[song]?[id]?[day] ?? bpm
                sections[song, default: [:]][id, default: [:]][day] = max(best, bpm)
                names[TempoLine(songPath: song, sectionID: id)] = name
            case .loop:
                return
            }
        }

        var lines: HeldTempoLines {
            HeldTempoLines(
                songs: songs.mapValues(Self.days),
                sections: Dictionary(
                    uniqueKeysWithValues: sections.map { ($0.key, sectionLines(of: $0.key)) }))
        }

        /// `song`'s sections with a line, in the order their lines start.
        private func sectionLines(of song: String) -> [SectionTempos] {
            (sections[song] ?? [:]).map { id, days in
                SectionTempos(
                    id: id, name: names[TempoLine(songPath: song, sectionID: id)] ?? "",
                    days: Self.days(days))
            }
            .sorted {
                ($0.days.first?.day ?? .distantPast, $0.id) < (
                    $1.days.first?.day ?? .distantPast, $1.id
                )
            }
        }

        private static func days(_ days: [Date: Int]) -> [DayTempo] {
            days.sorted { $0.key < $1.key }.map { DayTempo(day: $0.key, bpm: $0.value) }
        }
    }
}

/// What a tempo line follows: a song's whole, or one of its sections.
public struct TempoLine: Hashable, Sendable {
    /// The song's path in the library.
    public let songPath: String
    /// The section's identity; nil for the whole song.
    public let sectionID: String?

    /// The line of `sectionID` of the song at `songPath`, or the whole
    /// song's when nil.
    public init(songPath: String, sectionID: String?) {
        self.songPath = songPath
        self.sectionID = sectionID
    }
}

/// A tempo line as the chart's chooser lists it: a song's whole line, or
/// a section's, beneath its song's line when the song has one.
public struct TempoLineChoice: Equatable, Sendable {
    /// The line.
    public let line: TempoLine
    /// As shown: the song's name; a section's, beneath its song's line;
    /// or both, "Morning Light, Chorus", when the song has no line.
    public let name: String
    /// The song's name, and the section's after it: as VoiceOver says it,
    /// and as searched.
    public let label: String
    /// Whether it sits beneath its song's line.
    public let isIndented: Bool

    /// The choices of `lines`, in their order, the songs named by path with
    /// `songName` and the sections with `sectionName`.
    public static func choices(
        for lines: [TempoLine], songName: (String) -> String, sectionName: (TempoLine) -> String
    ) -> [TempoLineChoice] {
        let songsWithALine = Set(lines.filter { $0.sectionID == nil }.map(\.songPath))
        return lines.map { line in
            let song = songName(line.songPath)
            guard line.sectionID != nil else {
                return TempoLineChoice(line: line, name: song, label: song, isIndented: false)
            }
            let label = "\(song), \(sectionName(line))"
            let isIndented = songsWithALine.contains(line.songPath)
            return TempoLineChoice(
                line: line, name: isIndented ? sectionName(line) : label, label: label,
                isIndented: isIndented)
        }
    }

    /// Those of `choices` whose label holds `query`, each with its song's
    /// line; all of them when `query` is blank.
    public static func matching(
        _ query: String, in choices: [TempoLineChoice]
    )
        -> [TempoLineChoice]
    {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return choices }
        let matched = Set(choices.filter { $0.label.localizedStandardContains(words) }.map(\.line))
        let songs = Set(matched.map(\.songPath))
        return choices.filter {
            matched.contains($0.line)
                || ($0.line.sectionID == nil && songs.contains($0.line.songPath))
        }
    }
}

/// One section's tempo held for clean runs in a row of it, each day.
public struct SectionTempos: Equatable, Sendable {
    /// The section's identity.
    public let id: String
    /// Its name, as it was when last held.
    public let name: String
    /// The tempo held each day, oldest first.
    public let days: [DayTempo]

    /// The section `id`, called `name`, held at `days`.
    public init(id: String, name: String, days: [DayTempo]) {
        self.id = id
        self.name = name
        self.days = days
    }
}
