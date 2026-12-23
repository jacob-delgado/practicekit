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

/// The tempo lines Progress offers to chart: a song's whole, and each of
/// its sections apart.
struct TempoLinesTests {
    private static func day(_ number: Int) -> Date {
        Date(timeIntervalSince1970: 1_796_040_000 + Double(number) * 86_400)
    }

    private static let held = HeldTempoLines(
        songs: [
            songA: [DayTempo(day: day(0), bpm: 80)], songB: [DayTempo(day: day(2), bpm: 90)],
        ],
        sections: [
            songA: [
                SectionTempos(
                    id: .aChorus, name: "Chorus", days: [DayTempo(day: day(3), bpm: 70)])
            ],
            songC: [
                SectionTempos(id: .cSolo, name: "Solo", days: [DayTempo(day: day(1), bpm: 60)])
            ],
        ])

    @Test func linesGoSongBySongTheLatestFirstEachWholeBeforeItsSections() {
        // Act
        let lines = Self.held.lines(from: Self.day(0)).map(\.line)

        // Assert: A's chorus is the latest, so A first
        #expect(
            lines == [
                TempoLine(song: songA, sectionID: nil),
                TempoLine(song: songA, sectionID: .aChorus),
                TempoLine(song: songB, sectionID: nil),
                TempoLine(song: songC, sectionID: .cSolo),
            ])
    }

    @Test(arguments: [
        (chorus: 72, song: 63, ahead: SectionAhead(name: "Chorus", bpm: 72, tryWholeSongAt: 68)),
        (chorus: 68, song: 63, ahead: SectionAhead(name: "Chorus", bpm: 68, tryWholeSongAt: 68)),
        (chorus: 67, song: 63, ahead: nil),
    ])
    func aSectionWellAheadOfItsSongSuggestsTheWholeSong(
        chorus: Int, song: Int, ahead: SectionAhead?
    ) {
        // Arrange: the chorus held on its latest day against the song's,
        // after an earlier day further ahead
        let held = HeldTempoLines(
            songs: [
                songA: [DayTempo(day: Self.day(0), bpm: 60), DayTempo(day: Self.day(4), bpm: song)]
            ],
            sections: [
                songA: [
                    SectionTempos(
                        id: .aChorus, name: "Chorus",
                        days: [
                            DayTempo(day: Self.day(1), bpm: 90),
                            DayTempo(day: Self.day(5), bpm: chorus),
                        ])
                ]
            ])

        // Act
        let found = held.sectionAhead(ofSong: songA, by: 5)

        // Assert: 5 BPM up from the song, once the chorus is that far
        #expect(found == ahead)
    }

    @Test(arguments: [
        (song: 63, ahead: SectionAhead(name: "Chorus", bpm: 72, tryWholeSongAt: 66)),
        (song: 66, ahead: nil),
    ])
    func aSectionAheadNeverSuggestsTheSongPastFullSpeed(song: Int, ahead: SectionAhead?) {
        // Arrange: the chorus at 72, past the song's full speed of 66
        let held = HeldTempoLines(
            songs: [songA: [DayTempo(day: Self.day(0), bpm: song)]],
            sections: [
                songA: [
                    SectionTempos(
                        id: .aChorus, name: "Chorus", days: [DayTempo(day: Self.day(1), bpm: 72)])
                ]
            ])

        // Act
        let found = held.sectionAhead(ofSong: songA, by: 5, fullSpeedBPM: 66)

        // Assert: up to full speed, and nothing once the song is there
        #expect(found == ahead)
    }

    @Test func aLineWithNoDayFromTheFirstIsLeftOut() {
        // Act
        let lines = Self.held.lines(from: Self.day(2))

        // Assert: A's whole line and C's solo end before day 2, so neither
        // is a line to chart, though A's chorus is; every line has days
        #expect(
            lines.map(\.line) == [
                TempoLine(song: songA, sectionID: .aChorus),
                TempoLine(song: songB, sectionID: nil),
            ])
        #expect(lines.allSatisfy { !$0.days.isEmpty })
    }

    @Test func aSectionIsNamedAsItWasLastHeld() {
        // Arrange
        let lines = [
            TempoLine(song: songA, sectionID: .aChorus),
            TempoLine(song: songC, sectionID: .cSolo),
            TempoLine(song: songC, sectionID: .aChorus),
        ]

        // Act
        let names = lines.map(Self.held.name(of:))

        // Assert: C has no section a-chorus, though A does
        #expect(names == ["Chorus", "Solo", nil])
    }

    @Test func aSongsSectionsSayTheirLatestTempo() {
        // Arrange: A's chorus held at 66 then 70 and its verse at 60, from
        // day 1; its solo only on day 0
        let held = HeldTempoLines(
            songs: [songA: [DayTempo(day: Self.day(0), bpm: 62)]],
            sections: [
                songA: [
                    SectionTempos(
                        id: .aSolo, name: "Solo", days: [DayTempo(day: Self.day(0), bpm: 50)]),
                    SectionTempos(
                        id: .aChorus, name: "Chorus",
                        days: [
                            DayTempo(day: Self.day(1), bpm: 66),
                            DayTempo(day: Self.day(3), bpm: 70),
                        ]),
                    SectionTempos(
                        id: .aVerse, name: "Verse", days: [DayTempo(day: Self.day(2), bpm: 60)]),
                ]
            ])

        // Act
        let latest = held.latestTempos(ofSectionsOf: songA, from: Self.day(1))

        // Assert: in the order their lines start; the solo's ends before day 1
        #expect(
            latest == [
                LatestTempo(line: TempoLine(song: songA, sectionID: .aChorus), bpm: 70),
                LatestTempo(line: TempoLine(song: songA, sectionID: .aVerse), bpm: 60),
            ])
    }

    @Test(arguments: [(chorusDay: 4, said: Optional("Chorus")), (chorusDay: 2, said: nil)])
    func aSectionHeldSinceTheWholeSongIsNamed(chorusDay: Int, said: String?) {
        // Arrange: the whole song last held on day 3, the verse on day 1
        let held = HeldTempoLines(
            songs: [songA: [DayTempo(day: Self.day(3), bpm: 62)]],
            sections: [
                songA: [
                    SectionTempos(
                        id: .aVerse, name: "Verse", days: [DayTempo(day: Self.day(1), bpm: 60)]),
                    SectionTempos(
                        id: .aChorus, name: "Chorus",
                        days: [DayTempo(day: Self.day(chorusDay), bpm: 70)]),
                ]
            ])

        // Act
        let laterHeld = held.laterHeldSectionName(songA)

        // Assert: why the song's line stayed still, when a section moved
        #expect(laterHeld == said)
    }

    @Test(arguments: [
        (latest: 76, holds: true), (latest: 80, holds: true), (latest: 72, holds: false),
    ])
    func aSectionHoldsFullSpeedOnItsLatestDay(latest: Int, holds: Bool) {
        // Arrange: the chorus at 80 on day 1, then `latest`
        let chorus = TempoLine(song: songA, sectionID: .aChorus)
        let held = HeldTempoLines(
            songs: [:],
            sections: [
                songA: [
                    SectionTempos(
                        id: .aChorus, name: "Chorus",
                        days: [
                            DayTempo(day: Self.day(1), bpm: 80),
                            DayTempo(day: Self.day(2), bpm: latest),
                        ])
                ]
            ])

        // Act
        let holdsFullSpeed = held.holdsFullSpeed(chorus, fullSpeedBPM: 76)

        // Assert
        #expect(holdsFullSpeed == holds)
    }

    private static let songNames = [songA: "Morning Light", songC: "Harbor Road"]

    private static let sectionNames: [SectionID: String] = [
        .aChorus: "Chorus", .aChorus2: "Chorus", .aVerse: "Verse", .cSolo: "Solo",
        .cBridge: "Bridge",
    ]

    private static func choices(_ lines: [TempoLine]) -> [TempoLineChoice] {
        TempoLineChoice.choices(
            for: lines, songName: { songNames[$0] ?? "" },
            sectionName: { $0.sectionID.flatMap { sectionNames[$0] } ?? "" },
            sectionStart: { line in
                line.sectionID.flatMap {
                    ([.aChorus: "1:12", .aChorus2: "2:30"] as [SectionID: String])[$0]
                }
            })
    }

    @Test func aSectionSitsBeneathItsSongsLine() {
        // Act
        let choices = Self.choices([
            TempoLine(song: songA, sectionID: nil),
            TempoLine(song: songA, sectionID: .aChorus),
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
            TempoLine(song: songC, sectionID: .cSolo),
            TempoLine(song: songC, sectionID: .cBridge),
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
            TempoLine(song: songA, sectionID: nil),
            TempoLine(song: songA, sectionID: .aChorus),
            TempoLine(song: songA, sectionID: .aVerse),
            TempoLine(song: songA, sectionID: .aChorus2),
        ])

        // Assert: the verse needs no time; the two choruses do
        #expect(
            choices.map(\.name) == ["Morning Light", "Chorus (1:12)", "Verse", "Chorus (2:30)"])
        #expect(choices[1].label == "Morning Light, Chorus (1:12)")
    }

    @Test func aSearchShowsEachSectionFoundWithItsSong() {
        // Arrange
        let choices = Self.choices([
            TempoLine(song: songA, sectionID: nil),
            TempoLine(song: songA, sectionID: .aChorus),
            TempoLine(song: songC, sectionID: nil),
            TempoLine(song: songC, sectionID: .cBridge),
        ])

        // Act
        let shown = TempoLineChoice.matching(" chorus ", in: choices)

        // Assert
        #expect(shown.map(\.label) == ["Morning Light", "Morning Light, Chorus"])
        #expect(TempoLineChoice.matching("", in: choices) == choices)
    }
}
