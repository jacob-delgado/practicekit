import Foundation
import Tabs
import Testing

struct MusicXMLTests {
    /// A two-bar riff in drop D: bar 1 an open D power chord (strings 6 and
    /// 5) and two eighths, the second tied over; bar 2 a rest and the tied
    /// note's end, under a repeat, at 90 quarter notes a minute.
    static let riff = """
        <?xml version="1.0" encoding="UTF-8"?>
        <score-partwise version="4.0">
          <work><work-title>Riff</work-title></work>
          <part-list>
            <score-part id="P1"><part-name>Voice</part-name></score-part>
            <score-part id="P2"><part-name>Rhythm Guitar</part-name></score-part>
          </part-list>
          <part id="P1">
            <measure number="1"><note><rest/><duration>4</duration></note></measure>
          </part>
          <part id="P2">
            <measure number="1">
              <barline location="left"><repeat direction="forward"/></barline>
              <attributes>
                <divisions>2</divisions>
                <time><beats>3</beats><beat-type>4</beat-type></time>
                <staff-details>
                  <staff-lines>6</staff-lines>
                  <staff-tuning line="1"><tuning-step>D</tuning-step><tuning-octave>2</tuning-octave></staff-tuning>
                  <staff-tuning line="2"><tuning-step>A</tuning-step><tuning-octave>2</tuning-octave></staff-tuning>
                  <staff-tuning line="3"><tuning-step>D</tuning-step><tuning-octave>3</tuning-octave></staff-tuning>
                  <staff-tuning line="4"><tuning-step>G</tuning-step><tuning-octave>3</tuning-octave></staff-tuning>
                  <staff-tuning line="5"><tuning-step>B</tuning-step><tuning-octave>3</tuning-octave></staff-tuning>
                  <staff-tuning line="6"><tuning-step>E</tuning-step><tuning-octave>4</tuning-octave></staff-tuning>
                </staff-details>
              </attributes>
              <direction><sound tempo="90"/></direction>
              <note><duration>2</duration><notations><technical><string>6</string><fret>0</fret></technical></notations></note>
              <note><chord/><duration>2</duration><notations><technical><string>5</string><fret>0</fret></technical></notations></note>
              <note><grace/><notations><technical><string>4</string><fret>2</fret></technical></notations></note>
              <note><duration>1</duration><notations><technical><string>4</string><fret>3</fret></technical></notations></note>
              <note><duration>1</duration><tie type="start"/><notations><technical><string>4</string><fret>5</fret></technical></notations></note>
              <forward><duration>2</duration></forward>
            </measure>
            <measure number="2">
              <note><rest/><duration>2</duration></note>
              <note><duration>4</duration><tie type="stop"/><notations><technical><string>4</string><fret>5</fret></technical></notations></note>
              <barline location="right"><repeat direction="backward" times="2"/></barline>
            </measure>
          </part>
        </score-partwise>
        """

    private static func tabs(_ text: String, named name: String = "riff.musicxml") throws -> [Tab] {
        try TabFile.tabs(in: Data(text.utf8), named: name)
    }

    @Test func onlyTheTabPartIsRead() throws {
        // Act
        let tabs = try Self.tabs(Self.riff)

        // Assert
        #expect(tabs.map(\.part) == ["Rhythm Guitar"])
        #expect(tabs.first?.title == "Riff")
        #expect(tabs.first?.tempo == 90)
    }

    @Test func theTuningIsReadLowestStringFirst() throws {
        // Act & Assert: drop D
        #expect(try Self.tabs(Self.riff).first?.tuning == [38, 45, 50, 55, 59, 64])
    }

    @Test func notesHaveTheirStringFretAndTimeInQuarterNotes() throws {
        // Act
        let tab = try #require(try Self.tabs(Self.riff).first)
        let first = tab.bars[0].notes

        // Assert: string 6 is the lowest, 0; the grace note is left out
        #expect(first.map(\.string) == [0, 1, 2, 2])
        #expect(first.map(\.fret) == [0, 0, 3, 5])
        #expect(first.map(\.start) == [0, 0, 1, 1.5])
        #expect(first.map(\.length) == [1, 1, 0.5, 0.5])
        #expect(tab.bars[0].beats == 3)
        #expect(tab.bars[0].length == 3)
    }

    @Test func aRestMovesTimeOnAndATiedNoteContinues() throws {
        // Act
        let tab = try #require(try Self.tabs(Self.riff).first)
        let tied = try #require(tab.bars[1].notes.first)

        // Assert: the time signature carries over
        #expect(tied.start == 1)
        #expect(tied.isTied)
        #expect(tab.bars[1].beats == 3)
    }

    @Test func theRepeatIsPlayed() throws {
        // Act & Assert
        #expect(try Self.tabs(Self.riff).first?.playedBars == [0, 1, 0, 1])
    }

    @Test func aTabStaffBesideTheNotationIsReadOnItsOwn() throws {
        // Arrange: staff 1 written notes, staff 2 the tab, after a backup
        let text = """
            <score-partwise>
              <part-list><score-part id="P1"><part-name>Guitar</part-name></score-part></part-list>
              <part id="P1">
                <measure number="1">
                  <attributes><divisions>1</divisions></attributes>
                  <note><pitch><step>E</step><octave>3</octave></pitch><duration>2</duration><staff>1</staff></note>
                  <note><pitch><step>G</step><octave>3</octave></pitch><duration>2</duration><staff>1</staff></note>
                  <backup><duration>4</duration></backup>
                  <note><duration>2</duration><staff>2</staff><notations><technical><string>4</string><fret>2</fret></technical></notations></note>
                  <note><duration>2</duration><staff>2</staff><notations><technical><string>4</string><fret>5</fret></technical></notations></note>
                </measure>
              </part>
            </score-partwise>
            """

        // Act
        let tab = try #require(try Self.tabs(text).first)

        // Assert: standard tuning when none is given
        #expect(tab.bars[0].notes.map(\.start) == [0, 2])
        #expect(tab.bars[0].notes.map(\.fret) == [2, 5])
        #expect(tab.tuning == Tab.standard)
    }

    @Test func endingsSpanningBarsAreTakenInTurn() throws {
        // Arrange: |: 1 | 1. 2  3 :| 2. 4 |
        func bar(_ number: Int, _ barlines: String = "") -> String {
            "<measure number=\"\(number)\">\(barlines)<note><duration>4</duration><notations><technical><string>1</string><fret>\(number)</fret></technical></notations></note></measure>"
        }
        let text = """
            <score-partwise><part-list><score-part id="P1"/></part-list><part id="P1">
            \(bar(1, #"<barline location="left"><repeat direction="forward"/></barline>"#))
            \(bar(2, #"<barline location="left"><ending number="1" type="start"/></barline>"#))
            \(bar(3, #"<barline location="right"><ending number="1" type="stop"/><repeat direction="backward"/></barline>"#))
            \(bar(4, #"<barline location="left"><ending number="2" type="start"/></barline><barline location="right"><ending number="2" type="discontinue"/></barline>"#))
            </part></score-partwise>
            """

        // Act
        let tab = try #require(try Self.tabs(text).first)

        // Assert
        #expect(tab.playedBars == [0, 1, 2, 0, 3])
    }

    @Test func aScoreWithoutTabSaysSo() {
        // Arrange
        let text = """
            <score-partwise><part-list><score-part id="P1"/></part-list>
            <part id="P1"><measure number="1"><note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration></note></measure></part>
            </score-partwise>
            """

        // Act & Assert
        #expect(throws: TabFile.Failure.noTab) { try Self.tabs(text) }
    }

    @Test func aCompressedScoreIsFoundThroughItsContainer() throws {
        // Arrange
        let container = """
            <container><rootfiles><rootfile full-path="score/riff.xml"/></rootfiles></container>
            """
        let archive = ZipFixture.archive([
            .init(
                name: "mimetype", data: Data("application/vnd.recordare.musicxml".utf8),
                deflated: false),
            .init(name: "META-INF/container.xml", data: Data(container.utf8)),
            .init(name: "score/riff.xml", data: Data(Self.riff.utf8)),
        ])

        // Act
        let tabs = try TabFile.tabs(in: archive, named: "riff.mxl")

        // Assert
        #expect(tabs == (try Self.tabs(Self.riff)))
    }

    @Test(arguments: [("riff.gp5", TabFile.Failure.unsupported("gp5")), ("riff.mxl", .unreadable)])
    func oldOrDamagedFilesSaySo(name: String, failure: TabFile.Failure) {
        // Act & Assert
        #expect(throws: failure) { try TabFile.tabs(in: Data("not a zip".utf8), named: name) }
    }

    @Test func anArchiveThatWouldInflateTooFarIsRefused() {
        // Arrange: a small file claiming to be 100 MB
        let archive = ZipFixture.archive([
            .init(name: "score.xml", data: Data(Self.riff.utf8), claimedSize: 100_000_000)
        ])

        // Act & Assert
        #expect(throws: TabFile.Failure.unreadable) {
            try TabFile.tabs(in: archive, named: "riff.mxl")
        }
    }
}
