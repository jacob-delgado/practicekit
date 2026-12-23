import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "A" names in these tests.
private let songA = SongID()
/// The song "B" names in these tests.
private let songB = SongID()
/// The song "C" names in these tests.
private let songC = SongID()

/// Progress's tempo chart: which line it charts, and what it charts for
/// it, from one read.
struct TempoChartTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func day(_ number: Int) -> Date {
        Date(timeIntervalSince1970: 1_796_000_000 + Double(number) * 86_400)
    }

    private static let songALine = TempoLine(song: songA, sectionID: nil)
    private static let chorus = TempoLine(song: songA, sectionID: .chorus)
    private static let songBLine = TempoLine(song: songB, sectionID: nil)

    /// What song A's full-speed stage reads.
    private static let songAStage = SongHistory(
        held: [DayTempo(day: day(0), bpm: 80)],
        coldRuns: [ColdRunPoint(day: day(1), bpm: 70, isClean: false, guitar: .silent)],
        lastPlayed: nil)

    /// Song A held on days 0 and 5, its chorus on day 4, song B on day 3;
    /// A's cold runs on days 1 and 5, one over a loop on day 6, and what
    /// its full-speed stage reads; A able to play since `ableToPlay`. The
    /// range starts on `firstDay`.
    private static func read(from firstDay: Int = 2, ableToPlay: Int = 5) -> TempoChart.Read {
        let held = HeldTempoLines(
            songs: [
                songA: [DayTempo(day: day(0), bpm: 80), DayTempo(day: day(5), bpm: 90)],
                songB: [DayTempo(day: day(3), bpm: 100)],
            ],
            sections: [
                songA: [
                    SectionTempos(
                        id: .chorus, name: "Chorus", days: [DayTempo(day: day(4), bpm: 70)])
                ]
            ])
        let coldRuns = [
            ColdRunPoint(day: day(1), bpm: 70, isClean: false, guitar: .heard),
            ColdRunPoint(day: day(5), bpm: 85, isClean: true, guitar: .heard),
        ]
        return TempoChart.Read(
            held: held, coldRuns: [songA: coldRuns], coldRunsOverALoop: [songA: [day(1), day(6)]],
            stages: [songA: songAStage], canPlay: [songA: day(ableToPlay)],
            firstDay: day(firstDay))
    }

    @Test func theLineWantedIsChartedWhenItHasADayInTheRange() {
        // Act
        let chart = TempoChart(Self.read(), charting: Self.songBLine, calendar: Self.calendar)

        // Assert
        #expect(chart.lines == [Self.songALine, Self.chorus, Self.songBLine])
        #expect(chart.line == Self.songBLine)
        #expect(chart.heldEachDay == [DayTempo(day: Self.day(3), bpm: 100)])
    }

    @Test(arguments: [nil, TempoLine(song: songC, sectionID: nil)])
    func otherwiseTheMostRecentLineIsCharted(_ wanted: TempoLine?) {
        // Act
        let chart = TempoChart(Self.read(), charting: wanted, calendar: Self.calendar)

        // Assert
        #expect(chart.line == Self.songALine)
        #expect(chart.heldEachDay == [DayTempo(day: Self.day(5), bpm: 90)])
    }

    @Test func nothingHeldChartsNoLine() {
        // Act
        let chart = TempoChart.empty

        // Assert
        #expect(chart.lines.isEmpty)
        #expect(chart.line == nil)
        #expect(chart.heldEachDay.isEmpty)
    }

    @Test func aWholeSongsChartCarriesItsColdRunsAndFullSpeedDays() {
        // Act
        let chart = TempoChart(Self.read(), charting: Self.songALine, calendar: Self.calendar)

        // Assert: what its stage reads, and the range's
        #expect(chart.stage == Self.songAStage)
        #expect(chart.coldRuns.map(\.bpm) == [85])
        #expect(chart.coldRunsOverALoop == [Self.day(6)])
        #expect(chart.ableToPlayDay == Self.calendar.startOfDay(for: Self.day(5)))
        #expect(chart.songSections == [LatestTempo(line: Self.chorus, bpm: 70)])
        #expect(chart.wholeSongHeldEachDay.isEmpty)
    }

    @Test func aSectionsChartCarriesItsSongsLineBehindItAndNoColdRuns() {
        // Act
        let chart = TempoChart(Self.read(), charting: Self.chorus, calendar: Self.calendar)

        // Assert
        #expect(chart.heldEachDay == [DayTempo(day: Self.day(4), bpm: 70)])
        #expect(chart.wholeSongHeldEachDay == [DayTempo(day: Self.day(5), bpm: 90)])
        #expect(chart.sectionNames[Self.chorus] == "Chorus")
        #expect(chart.stage == .none)
        #expect(chart.coldRuns.isEmpty)
        #expect(chart.ableToPlayDay == nil)
    }

    @Test func aDayToPlayBeforeTheRangeIsNotMarked() {
        // Act: song A charted from day 2, able to play since day 1
        let chart = TempoChart(
            Self.read(ableToPlay: 1), charting: Self.songALine, calendar: Self.calendar)

        // Assert
        #expect(chart.line == Self.songALine)
        #expect(chart.ableToPlayDay == nil)
    }

    @Test func chartingAnotherLineChartsItFromTheSameRead() {
        // Arrange
        let chart = TempoChart(Self.read(), charting: Self.songALine, calendar: Self.calendar)

        // Act
        let charted = chart.charting(Self.chorus, calendar: Self.calendar)

        // Assert: the line named and its days agree
        #expect(charted.line == Self.chorus)
        #expect(charted.heldEachDay == [DayTempo(day: Self.day(4), bpm: 70)])
        #expect(charted.stage == .none)
        #expect(charted.lines == chart.lines)
    }
}
