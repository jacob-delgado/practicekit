import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// What Progress's tempo chart draws of `person`'s days from the day
    /// `firstDay` falls on, as `calendar` counts days, from their day
    /// summaries (``TempoChart/Read``): each line with a day in the range
    /// and those days, each song's cold runs in it and its days whose cold
    /// run was over a part, each read at its song's tempo now, a section
    /// named as its song names it now, retired or not; and, for each song
    /// with a whole line in the range, the few days its full-speed stage
    /// reads as of `now`
    /// (``songHistory(of:for:asOf:coldRunDaysToPass:calendar:)``), so the
    /// chart's every line charts from this one read. `canPlay` is when
    /// each song came into Can play. A song with no tempo has no line.
    /// Read as a long read, a span of days a slice, `between` run between
    /// turns, in a context of its own that never saves: All's decade is
    /// thousands of rows. Throws
    /// ``Failure/derivedFactsUpdating`` while the summaries are rebuilt,
    /// and `CancellationError` once its task is cancelled or `person`'s
    /// removal begins.
    public func tempoChartRead(
        of person: Person, from firstDay: Date, canPlay: [SongID: Date], asOf now: Date,
        coldRunDaysToPass: Int, calendar: Calendar = .current,
        between: () async throws -> Void = { await Task.yield() }
    ) async throws -> TempoChart.Read {
        try checkDerivedFactsCurrent(of: person)
        return try await readAtLength(of: person) { read in
            var days = ChartDays()
            var slices = SummarySlices(
                of: person.persistentModelID, from: DayNumber(firstDay, in: calendar),
                in: readingContext())
            while let rows = try slices.next() {
                days.add(rows.songs, rows.sections)
                try read.checkCancellation()
                try await between()
            }
            let held = days.lines(in: calendar)
            var stages: [SongID: SongHistory] = [:]
            var turnBegan = ContinuousClock.now
            for song in held.songs.keys {
                stages[song] = try songHistory(
                    of: song, for: person, asOf: now, coldRunDaysToPass: coldRunDaysToPass,
                    calendar: calendar)
                guard ContinuousClock.now - turnBegan > SliceSize.aim else { continue }
                try read.checkCancellation()
                try await between()
                turnBegan = .now
            }
            return TempoChart.Read(
                held: held, coldRuns: days.coldRuns(in: calendar),
                coldRunsOverALoop: days.daysOverAPart(in: calendar), stages: stages,
                canPlay: canPlay, firstDay: calendar.startOfDay(for: firstDay))
        }
    }
}

/// A person's day summaries from a first day on, a span of days a slice,
/// the span sized by how long the last slice took, aiming at
/// ``SliceSize/aim``, as days differ in their rows and Macs in their
/// speed.
@MainActor
private struct SummarySlices {
    /// The days a first slice reads: a month, as the file may be cold.
    private static let firstSpan = 32
    private static let longestSpan = 4_096

    private let person: PersistentIdentifier
    private let reading: ModelContext
    private let first: Int
    private var range: ClosedRange<Int>?
    private var cursor: Int?
    private var span = Self.firstSpan

    /// The slices of the summaries of the person `personID` from `first`
    /// on, read in `reading`.
    init(of personID: PersistentIdentifier, from first: DayNumber, in reading: ModelContext) {
        person = personID
        self.reading = reading
        self.first = first.rawValue
    }

    /// The next slice's rows, their songs read with them; nil past the
    /// newest day.
    mutating func next() throws -> (songs: [SongDaySummary], sections: [SectionDaySummary])? {
        if range == nil {
            guard let oldest = try edge(newest: false), let newest = try edge(newest: true)
            else { return nil }
            range = oldest...newest
            cursor = max(first, oldest)
        }
        guard let from = cursor, let last = range?.upperBound, from <= last else { return nil }
        let began = ContinuousClock.now
        let end = from + span
        let rows = (try songRows(from: from, to: end), try sectionRows(from: from, to: end))
        cursor = end
        let took = ContinuousClock.now - began
        span =
            took > .zero
            ? min(max(Int(Double(span) * (SliceSize.aim / took)), 1), Self.longestSpan)
            : min(span * 2, Self.longestSpan)
        return rows
    }

    private func songRows(from: Int, to end: Int) throws -> [SongDaySummary] {
        let personID = person
        var rows = FetchDescriptor<SongDaySummary>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= from
                    && $0.dayValue < end
            })
        rows.relationshipKeyPathsForPrefetching = [\.song]
        return try reading.fetch(rows)
    }

    private func sectionRows(from: Int, to end: Int) throws -> [SectionDaySummary] {
        let personID = person
        var rows = FetchDescriptor<SectionDaySummary>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= from
                    && $0.dayValue < end
            })
        rows.relationshipKeyPathsForPrefetching = [\.song]
        return try reading.fetch(rows)
    }

    /// The person's newest day with a song's summary, or their oldest.
    private func edge(newest: Bool) throws -> Int? {
        let personID = person
        var edge = FetchDescriptor<SongDaySummary>(
            predicate: #Predicate { $0.person.persistentModelID == personID },
            sortBy: [SortDescriptor(\.dayValue, order: newest ? .reverse : .forward)])
        edge.fetchLimit = 1
        return try reading.fetch(edge).first?.dayValue
    }
}

/// What the tempo chart draws, gathered a slice of summaries at a time
/// as values, each song's tempo read from its record when first met, and
/// its sections' names when one of them is.
@MainActor
private struct ChartDays {
    private var summaries = DaySummaries()
    private var tempos: [SongID: SongTempo] = [:]
    private var names: [SongID: [SectionID: String]] = [:]

    /// Adds a slice's rows.
    mutating func add(_ songRows: [SongDaySummary], _ sectionRows: [SectionDaySummary]) {
        for row in songRows where tempos[row.song.songID] == nil {
            tempos[row.song.songID] = row.song.tempo
        }
        for row in sectionRows where names[row.song.songID] == nil {
            tempos[row.song.songID] = row.song.tempo
            names[row.song.songID] = row.song.sectionNames
        }
        let slice = Journal.daySummaries(kept: songRows, sectionRows)
        summaries.songs.merge(slice.songs) { kept, _ in kept }
        summaries.sections.merge(slice.sections) { kept, _ in kept }
    }

    /// Each line's days, each day starting where `calendar` starts it.
    func lines(in calendar: Calendar) -> HeldTempoLines {
        var lines = HeldTempoLines.Builder()
        lines.add(summaries, at: { tempos[$0] }, sectionNames: { names[$0] ?? [:] })
        return lines.lines(in: calendar)
    }

    /// Each song's day's first cold run of the whole song, read at its
    /// tempo, oldest first.
    func coldRuns(in calendar: Calendar) -> [SongID: [ColdRunPoint]] {
        var runs: [SongID: [ColdRunPoint]] = [:]
        for (key, facts) in summaries.songs.sorted(by: { $0.key.day < $1.key.day }) {
            guard let run = facts.coldRun, let bpm = tempos[key.song]?.bpm(atSpeed: run.speed)
            else { continue }
            runs[key.song, default: []].append(
                ColdRunPoint(
                    day: key.day.start(in: calendar), bpm: bpm, isClean: run.isClean,
                    guitar: run.isGuitarOff ? .silent : .heard, keyShifted: run.isKeyShifted))
        }
        return runs
    }

    /// Each song's days its cold run was over a section or a loop and
    /// none over the whole song, in order.
    func daysOverAPart(in calendar: Calendar) -> [SongID: [Date]] {
        var days: [SongID: [Date]] = [:]
        let overAPart = summaries.songs.filter(\.value.coldRanOverAPart).keys
        for key in overAPart.sorted(by: { $0.day < $1.day }) {
            days[key.song, default: []].append(key.day.start(in: calendar))
        }
        return days
    }
}
