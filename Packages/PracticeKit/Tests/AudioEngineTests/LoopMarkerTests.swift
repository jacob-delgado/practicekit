import AudioEngine
import PracticeVocabulary
import Testing

struct LoopMarkerTests {
    @Test func startThenEndMakesALoop() throws {
        // Arrange
        var marker = LoopMarker.none
        marker.markStart(at: 10)

        // Act
        let start = try marker.markEnd(at: 18)

        // Assert
        #expect(start == 10)
        #expect(marker == .looping(10...18))
    }

    @Test func aStartMarkedIsReadUntilItsEnd() {
        // Arrange
        var marker = LoopMarker.none

        // Act
        marker.markStart(at: 12)

        // Assert
        #expect(marker.markedStart == 12)
    }

    @Test func aLoopHasNoStartWaiting() throws {
        // Arrange
        var marker = LoopMarker.startMarked(10)

        // Act
        try marker.markEnd(at: 18)

        // Assert
        #expect(marker.markedStart == nil)
    }

    @Test func anEndWithNoStartLoopsFromTheBeginning() throws {
        // Arrange
        var marker = LoopMarker.none

        // Act
        try marker.markEnd(at: 4)

        // Assert
        #expect(marker.range == 0...4)
    }

    /// ] at or before the start marked: said, naming the start, so the
    /// person learns where to press it.
    @Test(arguments: [6.0, 10])
    func anEndNotAfterTheStartIsRefusedNamingTheStart(at seconds: Double) {
        // Arrange
        var marker = LoopMarker.startMarked(10)

        // Act & Assert
        #expect(throws: LoopMarker.EndNotAfterStart(start: 10)) {
            try marker.markEnd(at: seconds)
        }
        #expect(marker == .startMarked(10))
    }

    @Test func aNewStartInsideALoopMovesItsStart() {
        // Arrange
        var marker = LoopMarker.looping(10...20)

        // Act
        marker.markStart(at: 14)

        // Assert
        #expect(marker == .looping(14...20))
    }

    @Test func aNewStartAfterALoopWaitsForANewEnd() {
        // Arrange
        var marker = LoopMarker.looping(10...20)

        // Act
        marker.markStart(at: 25)

        // Assert
        #expect(marker == .startMarked(25))
        #expect(marker.range == nil)
    }

    @Test func aNewEndKeepsTheLoopsStart() throws {
        // Arrange
        var marker = LoopMarker.looping(10...20)

        // Act
        try marker.markEnd(at: 30)

        // Assert
        #expect(marker.range == 10...30)
    }

    /// Clear Loop, and Cancel beside a start marked, leave nothing waiting
    /// for ].
    @Test func clearingDropsAStartMarked() {
        // Arrange
        var marker = LoopMarker.startMarked(10)

        // Act
        marker.set(nil)

        // Assert
        #expect(marker == .none)
    }

    @Test func aLoopsEdgesMoveByTheStep() {
        // Arrange: looping 4 to 8 seconds of a 60-second song
        var marker = LoopMarker.none
        marker.set(4...8)

        // Act: start half a second earlier, end half a second later
        marker.nudge(.start, by: -0.5, songLength: 60)
        marker.nudge(.end, by: 0.5, songLength: 60)

        // Assert
        #expect(marker.range == 3.5...8.5)
    }

    @Test func aNudgedLoopStaysInTheSongAndOpen() {
        // Arrange
        var marker = LoopMarker.none
        marker.set(0.2...59.8)

        // Act: past both ends, then the end onto the start
        marker.nudge(.start, by: -1, songLength: 60)
        marker.nudge(.end, by: 1, songLength: 60)
        let inSong = marker.range
        marker.nudge(.end, by: -100, songLength: 60)

        // Assert: never before 0 or past 60, and never shorter than 0.1 s
        #expect(inSong == 0...60)
        #expect(marker.range == 0...0.1)
    }

    @Test func nudgingWithoutALoopDoesNothing() {
        // Arrange
        var marker = LoopMarker.startMarked(5)

        // Act
        marker.nudge(.start, by: 1, songLength: 60)

        // Assert
        #expect(marker == .startMarked(5))
    }

    /// The verse, the chorus and the bridge, the chorus 40 to 60 seconds.
    /// A bar at 92 BPM in 4, in seconds: the leeway the player gives a
    /// loop past a section's edges.
    private static let bar = 2.6
    private static let chorus = SongSection(name: "Chorus", start: 40, end: 60)
    private static let sections = SongSections([
        SongSection(name: "Verse", start: 10, end: 40), chorus,
        SongSection(name: "Bridge", start: 60, end: 80),
    ])

    /// A part step loops its part from a bar before it to a bar after:
    /// the section strip and its row name the part all through the loop,
    /// not the sections its lead-in and landing bars pass through.
    @Test(arguments: [38.5, 50, 61.5])
    func aPartsLoopNamesItsPartAllThroughIt(seconds: Double) {
        // Arrange
        var marker = LoopMarker.none

        // Act
        marker = .loopingPart(38...62, part: Self.chorus.id)

        // Assert
        #expect(marker.section(playingAt: seconds, in: Self.sections, leeway: 2)?.name == "Chorus")
    }

    /// Played from outside the part's loop, as a click on another
    /// section's band plays from there, the section there is the one
    /// playing, so its Rename… and rig are that section's.
    @Test func outsideAPartsLoopTheSectionPlayingIsTheOneThere() {
        // Arrange
        let marker = LoopMarker.loopingPart(38...62, part: Self.chorus.id)

        // Act
        let playing = marker.section(playingAt: 20, in: Self.sections, leeway: 2)

        // Assert
        #expect(playing?.name == "Verse")
    }

    /// A loop the person set that is no section: the section under the
    /// playhead is the one playing.
    @Test func inALoopOfTheirOwnThatIsNoSectionTheSectionPlayingIsTheOneThere() {
        // Arrange: from the verse's end into the chorus's middle
        let marker = LoopMarker.looping(38...50)

        // Act
        let playing = marker.section(playingAt: 38.5, in: Self.sections, leeway: 2)

        // Assert
        #expect(playing?.name == "Verse")
    }

    /// A loop that is a section, holding it whole to within a bar past
    /// either edge, plays that section all through, through its lead-in
    /// and through a part marked inside it.
    @Test(arguments: [38.5, 54, 61.5])
    func aLoopThatIsASectionKeepsItPlayingThroughAPartInsideIt(seconds: Double) {
        // Arrange: a hard bar marked inside the chorus, which is looped
        // from a bar before it to a bar after
        let sections = SongSections(
            Self.sections.all + [SongSection(name: "Hard bar", start: 52, end: 56)])
        let marker = LoopMarker.looping(38...62)

        // Act
        let playing = marker.section(playingAt: seconds, in: sections, leeway: 2)

        // Assert
        #expect(playing?.name == "Chorus")
    }

    /// Runs over a loop the person set are the section's it spans, as a
    /// section's Loop sets it exactly, or [ and ] mark it a beat early
    /// to a bar late.
    @Test func aLoopOfTheirOwnIsOverTheSectionItSpans() {
        // Arrange
        let marker = LoopMarker.looping(39.5...62)

        // Act
        let looped = marker.sectionLooped(in: Self.sections, leeway: 2)

        // Assert
        #expect(looped?.name == "Chorus")
    }

    /// Two one-bar parts at the song's start loop over the same stretch,
    /// from the song's start to a bar past the second: each loop is its
    /// own part's, named in the strip and credited with its runs.
    @Test(arguments: ["Intro", "Verse"])
    func aPartsLoopIsItsOwnThoughAnotherPartsIsTheSame(part: String) throws {
        // Arrange
        let sections = SongSections([
            SongSection(name: "Intro", start: 0, end: 2),
            SongSection(name: "Verse", start: 2, end: 4),
        ])
        let looped = try #require(sections.all.first { $0.name == part })

        // Act
        let marker = LoopMarker.loopingPart(0...4, part: looped.id)

        // Assert
        #expect(marker.section(playingAt: 0.5, in: sections, leeway: 2)?.name == part)
        #expect(marker.sectionLooped(in: sections, leeway: 2)?.name == part)
    }

    /// Any other change of a part's loop makes it the person's own, which
    /// still plays the part while it holds it to within a bar each side,
    /// as the player measures it.
    @Test(arguments: LoopChange.allCases.filter { $0 != .clear })
    func aPartsLoopChangedWithinABarOfThePartStillPlaysIt(change: LoopChange) throws {
        // Arrange
        var marker = LoopMarker.loopingPart(38...62, part: Self.chorus.id)

        // Act
        try change.apply(to: &marker)

        // Assert: the person's own, over the chorus still
        #expect(!marker.loops(part: Self.chorus.id))
        #expect(
            marker.section(playingAt: 38.75, in: Self.sections, leeway: Self.bar)?.name
                == "Chorus")
    }

    @Test func aPartsLoopMovedMoreThanABarOffPlaysTheSectionUnderThePlayhead() {
        // Arrange
        var marker = LoopMarker.loopingPart(38...62, part: Self.chorus.id)

        // Act: its start moved into the verse, past a bar before the chorus
        marker.set(30...62)

        // Assert
        #expect(
            marker.section(playingAt: 35, in: Self.sections, leeway: Self.bar)?.name == "Verse")
    }

    @Test(arguments: LoopChange.allCases)
    func aPartsLoopIsThePartsUntilThePersonChangesIt(change: LoopChange) throws {
        // Arrange: the chorus's loop, its bars measured before its beats
        // were found, a moment off the loop measured after
        let partsLoop = LoopMarker.loopingPart(38...62, part: Self.chorus.id)
        var changed = partsLoop

        // Act
        try change.apply(to: &changed)

        // Assert
        #expect(partsLoop.loops(part: Self.chorus.id))
        #expect(!changed.loops(part: Self.chorus.id))
        #expect(!LoopMarker.looping(38...62).loops(part: Self.chorus.id))
    }

    /// The loop changes a person makes: [, ], a nudge of either edge, a
    /// loop set (a section's Loop, a drawn one), and Clear Loop.
    enum LoopChange: CaseIterable {
        case start, end, nudgeStart, nudgeEnd, set, clear

        func apply(to marker: inout LoopMarker) throws {
            switch self {
            case .start: marker.markStart(at: 38.5)
            case .end: try marker.markEnd(at: 61)
            case .nudgeStart: marker.nudge(.start, by: 0.5, songLength: 200)
            case .nudgeEnd: marker.nudge(.end, by: -0.5, songLength: 200)
            case .set: marker.set(38...62)
            case .clear: marker.set(nil)
            }
        }
    }
}
