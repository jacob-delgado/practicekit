import AudioEngine
import Observation
import PracticeVocabulary
import Synchronization
import Testing

@MainActor
struct SongPlaceTests {
    private static let verse = SongSection(name: "Verse", start: 0, end: 2)
    private static let chorus = SongSection(name: "Chorus", start: 2, end: 4)

    private static let lyrics = SongLyrics(lines: [
        .init(time: 0, text: "First line"), .init(time: 2, text: "Second line"),
    ])

    /// The place of a song with a verse on rig A, then a chorus on rig B,
    /// a line of its lyrics sung in each.
    private static func verseThenChorus() -> SongPlace {
        let place = SongPlace()
        let rigs = SectionRigs(slots: [verse.id: .rigA, chorus.id: .rigB])
        place.follow(SongSections([verse, chorus]), rigs: rigs)
        place.follow(lyrics)
        return place
    }

    /// The place of a song whose intro, on rig A, ends half a second in,
    /// then a verse on rig B to 2 seconds, its first line of lyrics sung
    /// throughout: a move can stay in a second and cross into the verse,
    /// or stay in the verse and cross into the next second.
    private static func shortIntroThenVerse() -> SongPlace {
        let intro = SongSection(name: "Intro", start: 0, end: 0.5)
        let verse = SongSection(name: "Verse", start: 0.5, end: 2)
        let place = SongPlace()
        let rigs = SectionRigs(slots: [intro.id: .rigA, verse.id: .rigB])
        place.follow(SongSections([intro, verse]), rigs: rigs)
        place.follow(lyrics)
        return place
    }

    @Test func theClockCountsTheWholeSecondsPlayed() {
        // Arrange
        let place = SongPlace()

        // Act
        place.move(to: 12.7)

        // Assert
        #expect(place.wholeSeconds == 12)
    }

    /// A position that isn't a number counts as the song's start, where
    /// a clock would count no whole seconds from it.
    @Test(arguments: [Double.nan, .infinity, -.infinity])
    func aPositionThatIsntANumberCountsAsTheStart(_ seconds: Double) {
        // Arrange
        let place = Self.verseThenChorus()
        place.move(to: 2.5)

        // Act
        place.move(to: seconds)

        // Assert
        #expect(place.wholeSeconds == 0)
        #expect(place.section == Self.verse)
    }

    @Test func aPositionTooFarToCountCountsWholeSecondsAClockReadsBack() {
        // Arrange
        let place = SongPlace()

        // Act
        place.move(to: 1e300)

        // Assert: counted, and read back through a Double, as the
        // waveform's slider reads it, unchanged rather than past Int
        #expect(place.wholeSeconds > 0)
        #expect(Int(exactly: Double(place.wholeSeconds)) == place.wholeSeconds)
    }

    @Test func theSectionPlayingIsTheOneTheSongIsIn() {
        // Arrange
        let place = Self.verseThenChorus()

        // Act
        place.move(to: 2.5)

        // Assert
        #expect(place.section == Self.chorus)
        #expect(place.sectionRig == .rigB)
    }

    @Test func theLyricsLineIsTheOneBeingSung() {
        // Arrange
        let place = Self.verseThenChorus()

        // Act
        place.move(to: 2.5)

        // Assert
        #expect(place.lyricsLine == 1)
    }

    @Test func inAPartsLoopTheSectionPlayingIsThePart() {
        // Arrange
        let place = Self.verseThenChorus()
        place.move(to: 2.5)

        // Act
        place.follow(.loopingPart(0...3, part: Self.verse.id), leeway: 1)

        // Assert
        #expect(place.section == Self.verse)
    }

    /// A loop the person set over the chorus, from a bar before it,
    /// plays the chorus through its lead-in: the place passes the loop's
    /// bar on.
    @Test func inALoopThatIsASectionTheSectionPlayingIsIt() {
        // Arrange: in the verse's last bar, half a second long
        let place = Self.verseThenChorus()
        place.move(to: 1.75)

        // Act
        place.follow(.looping(1.5...4), leeway: 0.5)

        // Assert
        #expect(place.section == Self.chorus)
    }

    /// "Chorus?" from 0:45, and "Into Chorus", saved, across its start.
    private static func chorusWithAWayInAcrossItsStart() -> SongPlace {
        let place = SongPlace()
        place.follow(
            SongSections([
                SongSection(name: "Into Chorus", start: 43, end: 47),
                Self.foundChorus,
            ]), rigs: SectionRigs())
        return place
    }

    private static let foundChorus = SongSection(
        name: "Chorus", start: 45, end: 75, isConfirmed: false)

    @Test func aBandChosenIsTheSectionPlayingWhileTheSongIsInIt() {
        // Arrange: at the chorus's start, as a click on it plays from there
        let place = Self.chorusWithAWayInAcrossItsStart()
        place.move(to: 45)

        // Act
        place.choose(Self.foundChorus.id)
        place.move(to: 46)

        // Assert: the chorus, not the saved way in across its start
        #expect(place.section == Self.foundChorus)
    }

    @Test func aBandChosenIsLetGoOnceTheSongLeavesIt() {
        // Arrange: the chorus chosen
        let place = Self.chorusWithAWayInAcrossItsStart()
        place.move(to: 45)
        place.choose(Self.foundChorus.id)

        // Act: back into the way in, before the chorus
        place.move(to: 44)
        place.move(to: 46)

        // Assert: the way in plays as it did before the choice
        #expect(place.section?.name == "Into Chorus")
    }

    @Test func aBandChosenIsLetGoAsTheLoopChanges() {
        // Arrange: the chorus chosen, a second into it
        let place = Self.chorusWithAWayInAcrossItsStart()
        place.move(to: 46)
        place.choose(Self.foundChorus.id)

        // Act: a loop set over the way in, the song still in the chorus
        place.follow(.looping(43...47), leeway: 2)

        // Assert: the loop's section, the choice let go
        #expect(place.section?.name == "Into Chorus")
    }

    @Test func sectionsChangedWhereTheSongStandsAreFollowed() {
        // Arrange
        let place = Self.verseThenChorus()
        place.move(to: 2.5)

        // Act
        place.follow(SongSections([Self.verse]), rigs: SectionRigs())

        // Assert
        #expect(place.section == nil)
        #expect(place.sectionRig == nil)
    }

    /// The play position moves about thirty times a second: a view
    /// showing the clock, the section, its rig or the lyrics' line is
    /// drawn again only as what it shows changes, though the move changes
    /// another of them.
    @Test(arguments: Shown.allCases)
    func aMoveWithinWhatAViewShowsLeavesItAlone(_ shown: Shown) {
        // Arrange
        let place = Self.shortIntroThenVerse()
        let move = shown.moveWithin
        place.move(to: move.from)
        let told = Self.tracking(shown, of: place)

        // Act
        place.move(to: move.to)

        // Assert
        #expect(!told.wasTold)
        #expect(shown.movedAnother(place))
    }

    @Test(arguments: Shown.allCases)
    func aMoveIntoAnotherTellsTheViewShowingIt(_ shown: Shown) {
        // Arrange
        let place = Self.verseThenChorus()
        place.move(to: 0.25)
        let told = Self.tracking(shown, of: place)

        // Act
        place.move(to: 2.5)

        // Assert
        #expect(told.wasTold)
    }

    /// Whether `place` has told a view reading what `shown` names that it
    /// changed, from now on.
    private static func tracking(_ shown: Shown, of place: SongPlace) -> Told {
        let told = Told()
        withObservationTracking {
            shown.read(place)
        } onChange: {
            told.tell()
        }
        return told
    }
}

/// Whether a view was told what it shows changed.
private final class Told: Sendable {
    private let told = Mutex(false)

    var wasTold: Bool { told.withLock { $0 } }

    func tell() { told.withLock { $0 = true } }
}

/// What a view showing part of a song's place reads.
enum Shown: CaseIterable, Sendable {
    case clock, section, sectionRig, lyricsLine

    @MainActor func read(_ place: SongPlace) {
        switch self {
        case .clock: _ = place.wholeSeconds
        case .section: _ = place.section
        case .sectionRig: _ = place.sectionRig
        case .lyricsLine: _ = place.lyricsLine
        }
    }

    /// A move in `shortIntroThenVerse()` within what this shows, across
    /// what another shows: the clock's within a second, into the verse;
    /// the others' within the verse, into the next second.
    var moveWithin: (from: Double, to: Double) {
        switch self {
        case .clock: (0.1, 0.75)
        case .section, .sectionRig, .lyricsLine: (0.75, 1.5)
        }
    }

    /// Whether the move within changed what it crossed into.
    @MainActor func movedAnother(_ place: SongPlace) -> Bool {
        switch self {
        case .clock: place.section?.name == "Verse"
        case .section, .sectionRig, .lyricsLine: place.wholeSeconds == 1
        }
    }
}
