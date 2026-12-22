import Foundation
import PracticeVocabulary

/// The tempo held for clean runs in a row each day: each song's, for runs
/// of the whole song, and each of its sections', counted apart.
public struct HeldTempoLines: Equatable, Sendable {
    /// Each song's line, by song, oldest day first.
    public let songs: [SongID: [DayTempo]]
    /// Each song's sections with a line, by song, in the order their
    /// lines start.
    public let sections: [SongID: [SectionTempos]]
    /// Each day's fastest clean run alone, by line, oldest day first: said
    /// beside the line's day, never as the line, which one lucky run would
    /// overstate.
    public let fastest: [TempoLine: [DayTempo]]

    /// Each song's line, and each of its sections', by song, with
    /// each line's `fastest` clean run alone each day.
    public init(
        songs: [SongID: [DayTempo]], sections: [SongID: [SectionTempos]],
        fastest: [TempoLine: [DayTempo]] = [:]
    ) {
        self.songs = songs
        self.sections = sections
        self.fastest = fastest
    }

    /// Every line with a day from `firstDay` on, and those days: song by
    /// song, the song with the latest day first (by ID on a tie), each
    /// song's whole line before its sections'.
    public func lines(from firstDay: Date) -> [(line: TempoLine, days: [DayTempo])] {
        func from(_ days: [DayTempo]) -> [DayTempo] { days.filter { $0.day >= firstDay } }
        let ids = Set(songs.keys).union(sections.keys)
        let bySong = ids.map { song in
            let parts = (sections[song] ?? []).map {
                (TempoLine(song: song, sectionID: $0.id), from($0.days))
            }
            let whole = (TempoLine(song: song, sectionID: nil), from(songs[song] ?? []))
            return (song, ([whole] + parts).filter { !$0.1.isEmpty })
        }
        .filter { !$0.1.isEmpty }
        let latest = { (lines: [(TempoLine, [DayTempo])]) in
            lines.compactMap(\.1.last?.day).max() ?? .distantPast
        }
        return bySong.sorted {
            (latest($0.1), $1.0.folderName) > (latest($1.1), $0.0.folderName)
        }
        .flatMap(\.1).map { (line: $0.0, days: $0.1) }
    }

    /// `line`'s days, oldest first; none for a line never held.
    public func days(of line: TempoLine) -> [DayTempo] {
        guard let section = line.sectionID else { return songs[line.song] ?? [] }
        return sections[line.song]?.first { $0.id == section }?.days ?? []
    }

    /// The section of `song` furthest ahead of the whole song, when one
    /// is at least `step` BPM ahead on their latest days, with the tempo
    /// to try the whole song at: `step` up from its own, never past
    /// `fullSpeedBPM`, the song's own tempo, when known. Section work
    /// lifts a section while the song's line stays flat, which reads as
    /// no progress unless it's said; nil with no whole-song line yet, or
    /// with the whole song held at full speed already.
    public func sectionAhead(
        ofSong song: SongID, by step: Int, fullSpeedBPM: Int? = nil
    ) -> SectionAhead? {
        guard let songBPM = songs[song]?.last?.bpm else { return nil }
        let furthest = (sections[song] ?? []).compactMap { section in
            section.days.last.map { (name: section.name, bpm: $0.bpm) }
        }
        .max { $0.bpm < $1.bpm }
        let tryAt = min(songBPM + step, fullSpeedBPM ?? .max)
        guard let furthest, furthest.bpm >= songBPM + step, tryAt > songBPM else { return nil }
        return SectionAhead(name: furthest.name, bpm: furthest.bpm, tryWholeSongAt: tryAt)
    }

    /// The sections of `song` with a day from `firstDay` on, each with its
    /// tempo on its latest day, in the order their lines start: what holds
    /// the song back, under its chart.
    public func latestTempos(ofSectionsOf song: SongID, from firstDay: Date) -> [LatestTempo] {
        (sections[song] ?? []).compactMap { section in
            guard let latest = section.days.last, latest.day >= firstDay else { return nil }
            return LatestTempo(
                line: TempoLine(song: song, sectionID: section.id), bpm: latest.bpm)
        }
    }

    /// The name of the section of `song` held on the latest day after the
    /// whole song's last: why the song's line stayed still while practice
    /// moved one of its parts. Nil with none since, or no whole-song line.
    public func sectionHeldSinceWholeSong(_ song: SongID) -> String? {
        guard let songDay = songs[song]?.last?.day else { return nil }
        return (sections[song] ?? [])
            .compactMap { section in section.days.last.map { (section.name, $0.day) } }
            .filter { $0.1 > songDay }
            .max { $0.1 < $1.1 }?.0
    }

    /// Whether `line` held `fullSpeedBPM`, its song's own tempo, on its
    /// latest day.
    public func holdsFullSpeed(_ line: TempoLine, fullSpeedBPM: Int) -> Bool {
        (days(of: line).last?.bpm ?? 0) >= fullSpeedBPM
    }

    /// The name of `line`'s section, as it was when last held; nil for a
    /// song's whole line, or a section without a line.
    public func name(of line: TempoLine) -> String? {
        sections[line.song]?.first { $0.id == line.sectionID }?.name
    }

    /// Collects the best tempo held each day, line by line, each on the
    /// day its session counts for.
    struct Builder {
        private var songs: [SongID: [DayNumber: Int]] = [:]
        private var sections: [SongID: [SectionID: [DayNumber: Int]]] = [:]
        private var names: [TempoLine: String] = [:]
        private var fastest: [TempoLine: [DayNumber: Int]] = [:]

        /// `bpm` was held on `day` over `coverage` of `song`; a section is
        /// named as it was in the latest held.
        mutating func hold(
            _ bpm: Int, on day: DayNumber, over coverage: RepCoverage, of song: SongID
        ) {
            switch coverage {
            case .wholeSong:
                songs[song, default: [:]][day] = max(songs[song]?[day] ?? bpm, bpm)
            case .section(let id, let name):
                let best = sections[song]?[id]?[day] ?? bpm
                sections[song, default: [:]][id, default: [:]][day] = max(best, bpm)
                names[TempoLine(song: song, sectionID: id)] = name
            case .loop, .clickAlone:
                return
            }
        }

        /// A clean run alone at `bpm` was played on `day` over `coverage`
        /// of `song`: the day's fastest is kept.
        mutating func play(
            _ bpm: Int, on day: DayNumber, over coverage: RepCoverage, of song: SongID
        ) {
            let line: TempoLine
            switch coverage {
            case .wholeSong: line = TempoLine(song: song, sectionID: nil)
            case .section(let id, _): line = TempoLine(song: song, sectionID: id)
            case .loop, .clickAlone: return
            }
            fastest[line, default: [:]][day] = max(fastest[line]?[day] ?? bpm, bpm)
        }

        /// `song`'s tempo on the latest day its whole was held; nil
        /// before it was.
        func latestHeld(ofSong song: SongID) -> Int? {
            songs[song]?.max { $0.key < $1.key }?.value
        }

        /// The latest day `song`'s whole was held; nil before it was.
        func latestDayHeld(ofSong song: SongID) -> DayNumber? {
            songs[song]?.keys.max()
        }

        /// The lines, each day starting where `calendar` starts it.
        func lines(in calendar: Calendar) -> HeldTempoLines {
            let days = { (days: [DayNumber: Int]) in Self.days(days, in: calendar) }
            return HeldTempoLines(
                songs: songs.mapValues(days),
                sections: Dictionary(
                    uniqueKeysWithValues: sections.map {
                        ($0.key, sectionLines(of: $0.key, in: calendar))
                    }),
                fastest: fastest.mapValues(days))
        }

        /// `song`'s sections with a line, in the order their lines start.
        private func sectionLines(of song: SongID, in calendar: Calendar) -> [SectionTempos] {
            (sections[song] ?? [:]).map { id, days in
                SectionTempos(
                    id: id, name: names[TempoLine(song: song, sectionID: id)] ?? "",
                    days: Self.days(days, in: calendar))
            }
            .sorted {
                ($0.days.first?.day ?? .distantPast, $0.id.text) < (
                    $1.days.first?.day ?? .distantPast, $1.id.text
                )
            }
        }

        /// `days`, oldest first, each starting where `calendar` starts it.
        private static func days(_ days: [DayNumber: Int], in calendar: Calendar) -> [DayTempo] {
            days.sorted { $0.key < $1.key }.map {
                DayTempo(day: $0.key.start(in: calendar), bpm: $0.value)
            }
        }
    }
}

/// A line's tempo on its latest day.
public struct LatestTempo: Equatable, Sendable {
    /// The line.
    public let line: TempoLine
    /// Its tempo held on its latest day.
    public let bpm: Int

    /// `line`, held at `bpm` on its latest day.
    public init(line: TempoLine, bpm: Int) {
        self.line = line
        self.bpm = bpm
    }
}

/// What a tempo line follows: a song's whole, or one of its sections.
public struct TempoLine: Hashable, Sendable {
    /// The song.
    public let song: SongID
    /// The section's identity; nil for the whole song.
    public let sectionID: SectionID?

    /// The line of `sectionID` of `song`, or the whole song's when nil.
    public init(song: SongID, sectionID: SectionID?) {
        self.song = song
        self.sectionID = sectionID
    }
}

/// A row of the chart's chooser: a song, which charts its whole line,
/// or one of its sections, beneath it. A song is listed above its
/// sections even without a line of its own, and then can't be chosen.
public struct TempoLineChoice: Equatable, Sendable {
    /// The line.
    public let line: TempoLine
    /// As shown: the song's name, or the section's, with where it starts
    /// when another of the song's sections shares its name.
    public let name: String
    /// The song's name, and the section's after it: as VoiceOver says it,
    /// and as searched.
    public let label: String
    /// Whether the line has days to chart; a song's own line may not.
    public let isChoosable: Bool

    /// Whether it is a section's, beneath its song.
    public var isSection: Bool { line.sectionID != nil }

    /// The rows for `lines`, each song's whole line before its sections',
    /// with a row for a song that has none: the songs named with
    /// `songName`, the sections with `sectionName`, and a section whose
    /// name repeats in its song with `sectionStart` too ("1:12").
    public static func choices(
        for lines: [TempoLine], songName: (SongID) -> String,
        sectionName: (TempoLine) -> String, sectionStart: (TempoLine) -> String?
    ) -> [TempoLineChoice] {
        let names = Dictionary(grouping: lines.filter { $0.sectionID != nil }) { line in
            SongSection(song: line.song, name: sectionName(line))
        }
        var listed: Set<SongID> = []
        return lines.flatMap { line -> [TempoLineChoice] in
            let song = songName(line.song)
            guard line.sectionID != nil else {
                listed.insert(line.song)
                return [TempoLineChoice(line: line, name: song, label: song, isChoosable: true)]
            }
            var name = sectionName(line)
            if names[SongSection(song: line.song, name: name)]?.count ?? 0 > 1,
                let start = sectionStart(line)
            {
                name += " (\(start))"
            }
            let section = TempoLineChoice(
                line: line, name: name, label: "\(song), \(name)", isChoosable: true)
            guard listed.insert(line.song).inserted else { return [section] }
            let songLine = TempoLine(song: line.song, sectionID: nil)
            return [
                TempoLineChoice(line: songLine, name: song, label: song, isChoosable: false),
                section,
            ]
        }
    }

    /// A section's name within its song.
    private struct SongSection: Hashable {
        let song: SongID
        let name: String
    }

    /// Those of `choices` whose label holds `query`, each with its song's
    /// row; all of them when `query` is blank.
    public static func matching(
        _ query: String, in choices: [TempoLineChoice]
    )
        -> [TempoLineChoice]
    {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return choices }
        let matched = Set(choices.filter { $0.label.localizedStandardContains(words) }.map(\.line))
        let songs = Set(matched.map(\.song))
        return choices.filter {
            matched.contains($0.line)
                || ($0.line.sectionID == nil && songs.contains($0.line.song))
        }
    }
}

/// A section held well ahead of its song: "Chorus is up to 72; try the
/// whole song at 68."
public struct SectionAhead: Equatable, Sendable {
    /// The section's name, as last held.
    public let name: String
    /// Its tempo held on its latest day.
    public let bpm: Int
    /// The tempo to try the whole song at.
    public let tryWholeSongAt: Int

    /// `name` held at `bpm`, the whole song to try at `tryWholeSongAt`.
    public init(name: String, bpm: Int, tryWholeSongAt: Int) {
        self.name = name
        self.bpm = bpm
        self.tryWholeSongAt = tryWholeSongAt
    }
}

/// One section's tempo held for clean runs in a row of it, each day.
public struct SectionTempos: Equatable, Sendable {
    /// The section's identity.
    public let id: SectionID
    /// Its name, as it was when last held.
    public let name: String
    /// The tempo held each day, oldest first.
    public let days: [DayTempo]

    /// The section `id`, called `name`, held at `days`.
    public init(id: SectionID, name: String, days: [DayTempo]) {
        self.id = id
        self.name = name
        self.days = days
    }
}
