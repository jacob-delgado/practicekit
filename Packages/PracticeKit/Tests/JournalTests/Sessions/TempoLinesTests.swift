import Foundation
import Journal
import Testing

/// The tempo lines Progress offers to chart: a song's whole, and each of
/// its sections apart.
struct TempoLinesTests {
    private static func day(_ number: Int) -> Date {
        Date(timeIntervalSince1970: 1_796_040_000 + Double(number) * 86_400)
    }

    private static let held = HeldTempoLines(
        songs: [
            "A": [DayTempo(day: day(0), bpm: 80)], "B": [DayTempo(day: day(2), bpm: 90)],
        ],
        sections: [
            "A": [
                SectionTempos(
                    id: "a-chorus", name: "Chorus", days: [DayTempo(day: day(3), bpm: 70)])
            ],
            "C": [
                SectionTempos(id: "c-solo", name: "Solo", days: [DayTempo(day: day(1), bpm: 60)])
            ],
        ])

    @Test func linesGoSongBySongTheLatestFirstEachWholeBeforeItsSections() {
        // Act
        let lines = Self.held.lines(from: Self.day(0)).map(\.line)

        // Assert: A's chorus is the latest, so A first
        #expect(
            lines == [
                TempoLine(songPath: "A", sectionID: nil),
                TempoLine(songPath: "A", sectionID: "a-chorus"),
                TempoLine(songPath: "B", sectionID: nil),
                TempoLine(songPath: "C", sectionID: "c-solo"),
            ])
    }

    @Test func aLineWithNoDayFromTheFirstIsLeftOutUnlessItsSectionsAreIn() {
        // Act
        let lines = Self.held.lines(from: Self.day(2))

        // Assert: A's whole line and C's solo end before day 2; A's whole
        // line stays, without its days, above its chorus's, which doesn't
        #expect(
            lines.map(\.line) == [
                TempoLine(songPath: "A", sectionID: nil),
                TempoLine(songPath: "A", sectionID: "a-chorus"),
                TempoLine(songPath: "B", sectionID: nil),
            ])
        #expect(lines.map(\.days.count) == [0, 1, 1])
    }

    @Test func aSectionIsNamedAsItWasLastHeld() {
        // Arrange
        let lines = [
            TempoLine(songPath: "A", sectionID: "a-chorus"),
            TempoLine(songPath: "C", sectionID: "c-solo"),
            TempoLine(songPath: "C", sectionID: "a-chorus"),
        ]

        // Act
        let names = lines.map(Self.held.name(of:))

        // Assert: C has no section a-chorus, though A does
        #expect(names == ["Chorus", "Solo", nil])
    }

    private static let songNames = ["A": "Morning Light", "C": "Harbor Road"]

    private static let sectionNames = [
        "a-chorus": "Chorus", "a-chorus-2": "Chorus", "a-verse": "Verse", "c-solo": "Solo",
        "c-bridge": "Bridge",
    ]

    private static func choices(_ lines: [TempoLine]) -> [TempoLineChoice] {
        TempoLineChoice.choices(
            for: lines, songName: { songNames[$0] ?? $0 },
            sectionName: { sectionNames[$0.sectionID ?? ""] ?? "" },
            sectionStart: { ["a-chorus": "1:12", "a-chorus-2": "2:30"][$0.sectionID ?? ""] })
    }

    @Test func aSectionSitsBeneathItsSongsLine() {
        // Act
        let choices = Self.choices([
            TempoLine(songPath: "A", sectionID: nil),
            TempoLine(songPath: "A", sectionID: "a-chorus"),
        ])

        // Assert
        #expect(choices.map(\.name) == ["Morning Light", "Chorus"])
        #expect(choices.map(\.label) == ["Morning Light", "Morning Light, Chorus"])
        #expect(choices.map(\.isSection) == [false, true])
        #expect(choices.map(\.isChoosable) == [true, true])
    }

    @Test func aSongWithoutALineOfItsOwnStillHeadsItsSectionsButCantBeChosen() {
        // Act
        let choices = Self.choices([
            TempoLine(songPath: "C", sectionID: "c-solo"),
            TempoLine(songPath: "C", sectionID: "c-bridge"),
        ])

        // Assert: the same layout as a song with a line
        #expect(choices.map(\.name) == ["Harbor Road", "Solo", "Bridge"])
        #expect(
            choices.map(\.label) == ["Harbor Road", "Harbor Road, Solo", "Harbor Road, Bridge"])
        #expect(choices.map(\.isSection) == [false, true, true])
        #expect(choices.map(\.isChoosable) == [false, true, true])
    }

    @Test func sectionsOfASongSharingANameSayWhereEachStarts() {
        // Act
        let choices = Self.choices([
            TempoLine(songPath: "A", sectionID: nil),
            TempoLine(songPath: "A", sectionID: "a-chorus"),
            TempoLine(songPath: "A", sectionID: "a-verse"),
            TempoLine(songPath: "A", sectionID: "a-chorus-2"),
        ])

        // Assert: the verse needs no time; the two choruses do
        #expect(
            choices.map(\.name) == ["Morning Light", "Chorus (1:12)", "Verse", "Chorus (2:30)"])
        #expect(choices[1].label == "Morning Light, Chorus (1:12)")
    }

    @Test func aSearchShowsEachSectionFoundWithItsSong() {
        // Arrange
        let choices = Self.choices([
            TempoLine(songPath: "A", sectionID: nil),
            TempoLine(songPath: "A", sectionID: "a-chorus"),
            TempoLine(songPath: "C", sectionID: nil),
            TempoLine(songPath: "C", sectionID: "c-bridge"),
        ])

        // Act
        let shown = TempoLineChoice.matching(" chorus ", in: choices)

        // Assert
        #expect(shown.map(\.label) == ["Morning Light", "Morning Light, Chorus"])
        #expect(TempoLineChoice.matching("", in: choices) == choices)
    }
}
