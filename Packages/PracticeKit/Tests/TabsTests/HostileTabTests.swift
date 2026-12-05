import Foundation
import Tabs
import Testing

/// Files made to crash a reader or exhaust memory are refused or read
/// safely.
struct HostileTabTests {
    private static func musicXML(_ attributes: String, note: String) -> Data {
        Data(
            """
            <score-partwise><part-list><score-part id="P1"/></part-list><part id="P1">
            <measure number="1"><attributes>\(attributes)</attributes>\(note)</measure>
            </part></score-partwise>
            """.utf8)
    }

    private static let fretted =
        "<note><duration>4</duration><notations><technical><string>1</string><fret>0</fret></technical></notations></note>"

    @Test(arguments: [
        #"<tuning-step>E</tuning-step><tuning-alter>1e30</tuning-alter><tuning-octave>2</tuning-octave>"#,
        #"<tuning-step>E</tuning-step><tuning-alter>nan</tuning-alter><tuning-octave>2</tuning-octave>"#,
        #"<tuning-step>E</tuning-step><tuning-octave>99999999999999999</tuning-octave>"#,
        #"<tuning-step>E</tuning-step><tuning-octave>-9223372036854775808</tuning-octave>"#,
    ])
    func anImpossibleTuningIsIgnored(tuning: String) throws {
        // Arrange: the six strings all tuned impossibly
        let lines = (1...6).map { "<staff-tuning line=\"\($0)\">\(tuning)</staff-tuning>" }
        let data = Self.musicXML(
            "<staff-details><staff-lines>6</staff-lines>\(lines.joined())</staff-details>",
            note: Self.fretted)

        // Act
        let tab = try #require(try TabFile.tabs(in: data, named: "x.musicxml").first)

        // Assert: standard tuning instead
        #expect(tab.tuning == Tab.standard)
    }

    @Test(arguments: [
        ("1e308", "1e308"), ("nan", "1e-300"), ("-inf", "0.0000001"),
        ("99999999999999999999999", "nan"),
    ])
    func anImpossibleDurationKeepsTimesFinite(duration: String, divisions: String) throws {
        // Arrange
        let note =
            "<note><duration>\(duration)</duration><notations><technical><string>1</string><fret>0</fret></technical></notations></note>"
        let data = Self.musicXML(
            "<divisions>\(divisions)</divisions><time><beats>99999999999</beats><beat-type>3</beat-type></time>",
            note: note + Self.fretted)

        // Act
        let tab = try #require(try TabFile.tabs(in: data, named: "x.musicxml").first)

        // Assert: every time a real number, and the time signature 4/4
        let notes = tab.bars[0].notes
        #expect(notes.allSatisfy { $0.start.isFinite && $0.length.isFinite })
        #expect(tab.bars[0].beats == 4 && tab.bars[0].beatUnit == 4)
    }

    @Test func aChangeOfDivisionsInsideABarDoesntRescaleWhatCameBefore() throws {
        // Arrange: a whole note counted in 1 division a quarter, then a
        // quarter counted in 8
        let note = { (duration: Int, fret: Int) in
            "<note><duration>\(duration)</duration><notations><technical><string>1</string><fret>\(fret)</fret></technical></notations></note>"
        }
        let data = Self.musicXML(
            "<divisions>1</divisions>",
            note: note(4, 1) + "<attributes><divisions>8</divisions></attributes>" + note(8, 2))

        // Act
        let tab = try #require(try TabFile.tabs(in: data, named: "x.musicxml").first)

        // Assert
        #expect(tab.bars[0].notes.map(\.start) == [0, 4])
        #expect(tab.bars[0].notes.map(\.length) == [4, 1])
    }

    @Test func aFileLargerThanAnyTabIsRefusedBeforeReading() {
        // Act & Assert
        #expect(throws: TabFile.Failure.tooLarge) {
            try TabFile.tabs(in: Data(count: 65 * 1024 * 1024), named: "x.musicxml")
        }
    }

    @Test func beatsWithNothingToKeepStillCountTowardTheLimit() {
        // Arrange: one bar whose voice lists 2.1 million beats with no notes
        let gpif = """
            <GPIF><Tracks><Track id="0"><Properties><Property name="Tuning"><Pitches>40 45 50 55 59 64</Pitches></Property></Properties></Track></Tracks>
            <MasterBars><MasterBar><Bars>0</Bars></MasterBar></MasterBars>
            <Bars><Bar id="0"><Voices>0</Voices></Bar></Bars>
            <Voices><Voice id="0"><Beats>\(String(repeating: "9 ", count: 2_100_000))</Beats></Voice></Voices>
            </GPIF>
            """
        let data = ZipFixture.archive([.init(name: "Content/score.gpif", data: Data(gpif.utf8))])

        // Act & Assert
        #expect(throws: TabFile.Failure.tooLarge) { try TabFile.tabs(in: data, named: "x.gp") }
    }

    @Test func moreStringsThanATuningIsGivenForGetAStandardTuning() throws {
        // Arrange: seven strings, no tuning, a note on the lowest (string 7)
        let note =
            "<note><duration>4</duration><notations><technical><string>7</string><fret>3</fret></technical></notations></note>"
        let data = Self.musicXML(
            "<staff-details><staff-lines>7</staff-lines></staff-details>", note: note)

        // Act
        let tab = try #require(try TabFile.tabs(in: data, named: "x.musicxml").first)

        // Assert: a 7-string's low B, and the note on it
        #expect(tab.tuning == [35, 40, 45, 50, 55, 59, 64])
        #expect(tab.bars[0].notes.map(\.string) == [0])
    }

    @Test func aNoteOnAStringTheTuningLacksIsDropped() throws {
        // Arrange: a Guitar Pro track tuned for four strings, a note on a sixth
        let gpif = """
            <GPIF><Tracks><Track id="0"><Properties><Property name="Tuning"><Pitches>28 33 38 43</Pitches></Property></Properties></Track></Tracks>
            <MasterBars><MasterBar><Bars>0</Bars></MasterBar></MasterBars>
            <Bars><Bar id="0"><Voices>0</Voices></Bar></Bars>
            <Voices><Voice id="0"><Beats>0</Beats></Voice></Voices>
            <Beats><Beat id="0"><Rhythm ref="0"/><Notes>0 1</Notes></Beat></Beats>
            <Notes>
            <Note id="0"><Properties><Property name="String"><String>5</String></Property><Property name="Fret"><Fret>1</Fret></Property></Properties></Note>
            <Note id="1"><Properties><Property name="String"><String>0</String></Property><Property name="Fret"><Fret>3</Fret></Property></Properties></Note>
            </Notes>
            <Rhythms><Rhythm id="0"><NoteValue>Whole</NoteValue></Rhythm></Rhythms></GPIF>
            """
        let data = ZipFixture.archive([.init(name: "Content/score.gpif", data: Data(gpif.utf8))])

        // Act
        let tab = try #require(try TabFile.tabs(in: data, named: "x.gp").first)

        // Assert
        #expect(tab.bars[0].notes.map(\.fret) == [3])
    }

    @Test(arguments: [
        (4, [40, 45, 50, 55]), (6, Tab.standard), (8, [30, 35, 40, 45, 50, 55, 59, 64]),
    ])
    func aStandardTuningForAnyNumberOfStrings(strings: Int, tuning: [Int]) {
        // Act & Assert
        #expect(Tab.standard(strings: strings) == tuning)
    }

    /// A Guitar Pro score whose `headers` bar headers all name one bar of
    /// `beats` one-note beats.
    private static func guitarPro(headers: Int, beats: Int) -> Data {
        let header = "<MasterBar><Time>4/4</Time><Bars>0</Bars></MasterBar>"
        let gpif = """
            <GPIF><Tracks><Track id="0"><Name>G</Name><Properties><Property name="Tuning"><Pitches>40 45 50 55 59 64</Pitches></Property></Properties></Track></Tracks>
            <MasterBars>\(String(repeating: header, count: headers))</MasterBars>
            <Bars><Bar id="0"><Voices>0</Voices></Bar></Bars>
            <Voices><Voice id="0"><Beats>\(Array(repeating: "0", count: beats).joined(separator: " "))</Beats></Voice></Voices>
            <Beats><Beat id="0"><Rhythm ref="0"/><Notes>0</Notes></Beat></Beats>
            <Notes><Note id="0"><Properties><Property name="String"><String>0</String></Property><Property name="Fret"><Fret>0</Fret></Property></Properties></Note></Notes>
            <Rhythms><Rhythm id="0"><NoteValue>16th</NoteValue></Rhythm></Rhythms></GPIF>
            """
        return ZipFixture.archive([.init(name: "Content/score.gpif", data: Data(gpif.utf8))])
    }

    @Test func barHeadersAllNamingOneBarCantMultiplyPastTheLimit() {
        // Arrange: a few kilobytes asking for 20,000 bars of 16 notes
        let data = Self.guitarPro(headers: 20_000, beats: 16)

        // Act & Assert
        #expect(throws: TabFile.Failure.tooLarge) { try TabFile.tabs(in: data, named: "x.gp") }
    }

    @Test func tooManyNotesAreRefused() {
        // Arrange: 2,000 bars of 200 notes, 400,000 in all
        let data = Self.guitarPro(headers: 2_000, beats: 200)

        // Act & Assert
        #expect(throws: TabFile.Failure.tooLarge) { try TabFile.tabs(in: data, named: "x.gp") }
    }

    @Test func aSongSizedScoreIsWellWithinTheLimits() throws {
        // Act: 400 bars of sixteen notes
        let tabs = try TabFile.tabs(in: Self.guitarPro(headers: 400, beats: 16), named: "x.gp")

        // Assert
        #expect(tabs.first?.bars.count == 400)
    }
}
