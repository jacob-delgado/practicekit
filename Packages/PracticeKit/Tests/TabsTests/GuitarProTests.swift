import Foundation
import Tabs
import Testing

struct GuitarProTests {
    /// Two tracks (drums, which have no tuning, and a guitar in E♭), two
    /// bars of 3/4 under a repeat with first and second endings, at a
    /// dotted quarter of 60 (90 quarter notes a minute).
    static let score = """
        <?xml version="1.0" encoding="utf-8"?>
        <GPIF>
          <Score><Title><![CDATA[Song]]></Title></Score>
          <MasterTrack>
            <Tracks>0 1</Tracks>
            <Automations>
              <Automation><Type>Tempo</Type><Linear>false</Linear><Bar>0</Bar><Position>0</Position><Value>60 3</Value></Automation>
            </Automations>
          </MasterTrack>
          <Tracks>
            <Track id="0"><Name><![CDATA[Drums]]></Name></Track>
            <Track id="1"><Name><![CDATA[Lead]]></Name>
              <Staves><Staff><Properties>
                <Property name="Tuning"><Pitches>39 44 49 54 58 63</Pitches></Property>
              </Properties></Staff></Staves>
            </Track>
          </Tracks>
          <MasterBars>
            <MasterBar><Time>3/4</Time><Repeat start="true" end="false" count="0"/><Bars>0 1</Bars></MasterBar>
            <MasterBar><Time>3/4</Time><Repeat start="false" end="true" count="2"/><AlternateEndings>1</AlternateEndings><Bars>2 3</Bars></MasterBar>
            <MasterBar><Time>3/4</Time><AlternateEndings>2</AlternateEndings><Bars>4 5</Bars></MasterBar>
          </MasterBars>
          <Bars>
            <Bar id="0"><Voices>0 -1 -1 -1</Voices></Bar>
            <Bar id="1"><Voices>1 -1 -1 -1</Voices></Bar>
            <Bar id="2"><Voices>0 -1 -1 -1</Voices></Bar>
            <Bar id="3"><Voices>2 -1 -1 -1</Voices></Bar>
            <Bar id="4"><Voices>0 -1 -1 -1</Voices></Bar>
            <Bar id="5"><Voices>3 -1 -1 -1</Voices></Bar>
          </Bars>
          <Voices>
            <Voice id="0"><Beats>0</Beats></Voice>
            <Voice id="1"><Beats>1 2 3 4</Beats></Voice>
            <Voice id="2"><Beats>5 5 5 0</Beats></Voice>
            <Voice id="3"><Beats>6</Beats></Voice>
          </Voices>
          <Beats>
            <Beat id="0"><Rhythm ref="2"/></Beat>
            <Beat id="1"><Rhythm ref="0"/><Notes>0 1</Notes></Beat>
            <Beat id="2"><GraceNotes>BeforeBeat</GraceNotes><Rhythm ref="3"/><Notes>2</Notes></Beat>
            <Beat id="3"><Rhythm ref="1"/><Notes>3</Notes></Beat>
            <Beat id="4"><Rhythm ref="3"/><Notes>4</Notes></Beat>
            <Beat id="5"><Rhythm ref="4"/><Notes>5</Notes></Beat>
            <Beat id="6"><Rhythm ref="2"/><Notes>6</Notes></Beat>
          </Beats>
          <Notes>
            <Note id="0"><Properties><Property name="String"><String>0</String></Property><Property name="Fret"><Fret>0</Fret></Property></Properties></Note>
            <Note id="1"><Properties><Property name="String"><String>1</String></Property><Property name="Fret"><Fret>2</Fret></Property></Properties></Note>
            <Note id="2"><Properties><Property name="String"><String>3</String></Property><Property name="Fret"><Fret>4</Fret></Property></Properties></Note>
            <Note id="3"><Properties><Property name="String"><String>3</String></Property><Property name="Fret"><Fret>5</Fret></Property></Properties></Note>
            <Note id="4"><Tie origin="false" destination="true"/><Properties><Property name="String"><String>3</String></Property><Property name="Fret"><Fret>5</Fret></Property></Properties></Note>
            <Note id="5"><Properties><Property name="String"><String>5</String></Property><Property name="Fret"><Fret>12</Fret></Property></Properties></Note>
            <Note id="6"><Properties><Property name="String"><String>2</String></Property><Property name="Fret"><Fret>7</Fret></Property></Properties></Note>
          </Notes>
          <Rhythms>
            <Rhythm id="0"><NoteValue>Quarter</NoteValue></Rhythm>
            <Rhythm id="1"><NoteValue>Quarter</NoteValue><AugmentationDot count="1"/></Rhythm>
            <Rhythm id="2"><NoteValue>Half</NoteValue><AugmentationDot count="1"/></Rhythm>
            <Rhythm id="3"><NoteValue>Eighth</NoteValue></Rhythm>
            <Rhythm id="4"><NoteValue>Eighth</NoteValue><PrimaryTuplet num="3" den="2"/></Rhythm>
          </Rhythms>
        </GPIF>
        """

    private static func tabs(_ gpif: String = score) throws -> [Tab] {
        let archive = ZipFixture.archive([
            .init(name: "VERSION", data: Data("7.0".utf8), deflated: false),
            .init(name: "Content/score.gpif", data: Data(gpif.utf8)),
        ])
        return try TabFile.tabs(in: archive, named: "song.gp")
    }

    @Test func onlyTracksWithATuningAreRead() throws {
        // Act
        let tabs = try Self.tabs()

        // Assert
        #expect(tabs.map(\.part) == ["Lead"])
        #expect(tabs.first?.title == "Song")
        #expect(tabs.first?.tuning == [39, 44, 49, 54, 58, 63])
    }

    @Test func aDottedQuarterTempoIsCountedInQuarters() throws {
        // Act & Assert: 60 dotted quarters is 90 quarters
        #expect(try Self.tabs().first?.tempo == 90)
    }

    @Test func notesFollowTheirRhythmsAndGraceNotesTakeNoTime() throws {
        // Act
        let bar = try #require(try Self.tabs().first?.bars.first)

        // Assert: a quarter (two notes), a dotted quarter, an eighth tied on
        #expect(bar.notes.map(\.string) == [0, 1, 3, 3])
        #expect(bar.notes.map(\.fret) == [0, 2, 5, 5])
        #expect(bar.notes.map(\.start) == [0, 0, 1, 2.5])
        #expect(bar.notes.map(\.length) == [1, 1, 1.5, 0.5])
        #expect(bar.notes.map(\.isTied) == [false, false, false, true])
        #expect(bar.beats == 3)
    }

    @Test func tripletsShareTheirBeat() throws {
        // Act
        let bar = try #require(try Self.tabs().first?.bars[1])

        // Assert: three triplet eighths in one quarter
        let starts = bar.notes.map(\.start)
        #expect(starts.count == 3)
        #expect(abs(starts[1] - 1 / 3) < 1e-9)
        #expect(abs(starts[2] - 2 / 3) < 1e-9)
    }

    @Test func repeatsAndEndingsArePlayedInOrder() throws {
        // Act & Assert
        #expect(try Self.tabs().first?.playedBars == [0, 1, 0, 2])
    }

    @Test func aGPFileWithoutAScoreIsUnreadable() {
        // Arrange
        let archive = ZipFixture.archive([.init(name: "VERSION", data: Data("7.0".utf8))])

        // Act & Assert
        #expect(throws: TabFile.Failure.unreadable) {
            try TabFile.tabs(in: archive, named: "song.gp")
        }
    }
}
