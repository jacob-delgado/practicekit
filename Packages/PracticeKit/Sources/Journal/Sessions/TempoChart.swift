import Foundation
import PracticeVocabulary

/// Progress's tempo chart: the lines with a day in the range, and the one
/// charted with all it shows, worked out from one read. The line named
/// and the days, cold runs and full-speed verdict charted are always the
/// same line's: choosing another charts it from what was read, with no
/// read to fail between them.
public struct TempoChart: Equatable, Sendable {
    /// What the chart is worked out from, read at once.
    public struct Read: Equatable, Sendable {
        /// Every line ever, whatever the range: how far past full speed a
        /// song is takes every day.
        public let held: HeldTempoLines
        /// Each song's cold runs ever, by song.
        public let coldRuns: [SongID: [ColdRunPoint]]
        /// Each song's days whose cold run was over a section or a loop
        /// and none over the whole song, ever, by song.
        public let coldRunsOverALoop: [SongID: [Date]]
        /// The day each song came into Can play, by song.
        public let canPlay: [SongID: Date]
        /// The range's first day.
        public let firstDay: Date

        /// What was read for the range from `firstDay`.
        public init(
            held: HeldTempoLines, coldRuns: [SongID: [ColdRunPoint]],
            coldRunsOverALoop: [SongID: [Date]], canPlay: [SongID: Date], firstDay: Date
        ) {
            self.held = held
            self.coldRuns = coldRuns
            self.coldRunsOverALoop = coldRunsOverALoop
            self.canPlay = canPlay
            self.firstDay = firstDay
        }
    }

    private let read: Read
    /// The lines with a day in the range: song by song, the most recent
    /// first, each song's whole line before its sections'.
    public let lines: [TempoLine]
    /// The line charted: the one wanted if it has a day in the range, else
    /// the most recent; nil only with no lines.
    public let line: TempoLine?
    /// The names of the sections with a line, by line.
    public let sectionNames: [TempoLine: String]
    /// The line's tempo held for the method's clean runs in a row, each
    /// day in the range.
    public let best: [DayTempo]
    /// Behind a section's line, its whole song's, each day in the range;
    /// none behind a song's own line.
    public let wholeSong: [DayTempo]
    /// The whole song's tempo held each day ever, when the line is the
    /// whole song's: cold runs and full speed are the whole song's.
    public let heldEver: [DayTempo]
    /// The whole song's cold runs ever, when the line is the whole song's.
    public let coldRunsEver: [ColdRunPoint]
    /// Those in the range.
    public let coldRuns: [ColdRunPoint]
    /// The days in the range the song's cold run was over a section or a
    /// loop, when the line is the whole song's.
    public let coldRunsOverALoop: [Date]
    /// The line's fastest clean run alone each day in the range.
    public let fastestRuns: [DayTempo]
    /// The day the song came into Can play, when the line is the whole
    /// song's and the day is in the range.
    public let ableToPlayDay: Date?
    /// Under a whole song's line, its sections with a line in the range,
    /// each with its latest tempo.
    public let songSections: [LatestTempo]
    /// Under a whole song's line, the section held on a later day than
    /// the song's line last moved.
    public let sectionHeldSince: String?

    /// Every line ever, for what a line says beyond its days.
    public var held: HeldTempoLines { read.held }

    /// A chart with nothing read.
    public static let empty = TempoChart(
        Read(
            held: HeldTempoLines(songs: [:], sections: [:]), coldRuns: [:],
            coldRunsOverALoop: [:], canPlay: [:], firstDay: .distantPast),
        charting: nil)

    /// The chart of `read`, charting `wanted` if it has a day in the
    /// range, else the most recent line.
    public init(_ read: Read, charting wanted: TempoLine?, calendar: Calendar = .current) {
        self.read = read
        let held = read.held
        let days = held.lines(from: read.firstDay)
        let lines = days.map(\.line)
        let line = wanted.flatMap { lines.contains($0) ? $0 : nil } ?? lines.first
        let song = line?.sectionID == nil ? line?.song : nil
        let coldRunsEver = song.flatMap { read.coldRuns[$0] } ?? []
        self.lines = lines
        self.line = line
        sectionNames = Dictionary(
            uniqueKeysWithValues: lines.compactMap { line in held.name(of: line).map { (line, $0) }
            })
        best = days.first { $0.line == line }?.days ?? []
        wholeSong =
            line.flatMap { line in
                guard line.sectionID != nil else { return nil }
                let whole = TempoLine(song: line.song, sectionID: nil)
                return days.first { $0.line == whole }?.days
            } ?? []
        heldEver = song.flatMap { held.songs[$0] } ?? []
        self.coldRunsEver = coldRunsEver
        coldRuns = coldRunsEver.filter { $0.day >= read.firstDay }
        coldRunsOverALoop =
            song.flatMap { read.coldRunsOverALoop[$0] }?.filter { $0 >= read.firstDay } ?? []
        fastestRuns = line.flatMap { held.fastest[$0] }?.filter { $0.day >= read.firstDay } ?? []
        ableToPlayDay = song.flatMap { read.canPlay[$0] }.map(calendar.startOfDay)
            .flatMap { $0 >= read.firstDay ? $0 : nil }
        songSections = song.map { held.latestTempos(ofSectionsOf: $0, from: read.firstDay) } ?? []
        sectionHeldSince = song.flatMap(held.sectionHeldSinceWholeSong)
    }

    /// The same read, charting `line`, or the most recent line if it has
    /// no day in the range.
    public func charting(_ line: TempoLine, calendar: Calendar = .current) -> TempoChart {
        TempoChart(read, charting: line, calendar: calendar)
    }
}
