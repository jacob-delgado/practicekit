import PracticeVocabulary
import Testing

/// A section lying inside another, or across where two meet: each drawn
/// whole on a row of its own beneath the one around it, none hidden, and
/// the innermost the one playing.
struct NestedSectionsTests {
    /// A bar at 92 BPM in 4, in seconds.
    private static let bar = 2.6
    /// The sections found in a song: "Verse?" 0:15–0:45, "Chorus?"
    /// 0:45–1:15 and "Verse?" 1:15–1:45, each a suggestion.
    private static let firstVerse = SongSection(
        name: "Verse", start: 15, end: 45, isConfirmed: false)
    private static let chorus = SongSection(name: "Chorus", start: 45, end: 75, isConfirmed: false)
    private static let secondVerse = SongSection(
        name: "Verse", start: 75, end: 105, isConfirmed: false)
    private static let found = SongSections([firstVerse, chorus, secondVerse])

    /// Each row's sections by name, top row first.
    private static func names(_ rows: [[SongSection]]) -> [[String]] {
        rows.map { $0.map(\.name) }
    }

    @Test func aPartSavedInsideASuggestionTakesTheRowBeneathIt() {
        // Arrange
        var sections = Self.found

        // Act
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)

        // Assert
        #expect(Self.names(sections.rows()) == [["Verse", "Chorus", "Verse"], ["Hard bar"]])
        #expect(sections.all.first { $0.id == Self.chorus.id }?.range == 45...75)
    }

    @Test func aPartShorterThanABarInsideASuggestionStillNests() {
        // Arrange
        var sections = Self.found

        // Act: a bend of a second and a half
        sections.save(SongSection(name: "Bend", start: 60, end: 61.5), leeway: Self.bar)

        // Assert
        #expect(Self.names(sections.rows()) == [["Verse", "Chorus", "Verse"], ["Bend"]])
        #expect(sections.all.first { $0.id == Self.chorus.id }?.range == 45...75)
    }

    @Test func aSpotAcrossWhereTwoMeetNestsAndMovesNoEdge() {
        // Arrange
        var sections = Self.found

        // Act: under a bar each side of where the chorus starts
        sections.save(SongSection(name: "Into Chorus", start: 43, end: 47), leeway: Self.bar)

        // Assert
        #expect(Self.names(sections.rows()) == [["Verse", "Chorus", "Verse"], ["Into Chorus"]])
        #expect(sections.all.first { $0.id == Self.firstVerse.id }?.end == 45)
        #expect(sections.all.first { $0.id == Self.chorus.id }?.start == 45)
    }

    @Test func aSectionSavedBesideASuggestionMovesItsEdgeToItsOwn() {
        // Arrange
        var sections = Self.found

        // Act: the chorus, a second wider each side, on its downbeats
        sections.save(SongSection(name: "Chorus", start: 44, end: 76), leeway: Self.bar)

        // Assert: one row, each verse meeting it
        #expect(sections.rows().count == 1)
        #expect(sections.all.map(\.range) == [15...44, 44...76, 76...105])
    }

    @Test func savingTheSamePartAsASuggestionConfirmsItKeepingItsIdentity() throws {
        // Arrange
        var sections = Self.found

        // Act
        sections.save(SongSection(name: "Big Chorus", start: 44, end: 76), leeway: Self.bar)

        // Assert: the suggestion, confirmed, named and edged as saved,
        // and no second section over its stretch
        let saved = try #require(sections.all.first { $0.id == Self.chorus.id })
        #expect(saved.name == "Big Chorus")
        #expect(saved.range == 44...76)
        #expect(saved.isConfirmed)
        #expect(sections.all.count == 3)
    }

    @Test func confirmingTheSectionAroundAPartMovesNoRow() {
        // Arrange: Hard bar inside the chorus
        var sections = Self.found
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)
        let before = sections.rows().map { $0.map(\.id) }
        var confirmed = Self.chorus
        confirmed.isConfirmed = true

        // Act: Looks Right on the chorus
        sections.update(confirmed)

        // Assert
        #expect(sections.all.first { $0.id == Self.chorus.id }?.isConfirmed == true)
        #expect(sections.rows().map { $0.map(\.id) } == before)
    }

    @Test func aSectionAcrossAnotherByMoreThanABarTakesTheRowBeneath() {
        // Arrange
        var sections = Self.found

        // Act: the chorus marked five seconds early and ten short
        sections.save(SongSection(name: "Chorus", start: 40, end: 65), leeway: Self.bar)

        // Assert: both kept whole, the guess on the form's row
        #expect(
            Self.names(sections.rows()) == [["Verse", "Chorus", "Verse"], ["Chorus"]])
        let suggested = sections.all.filter { !$0.isConfirmed }
        #expect(suggested.map(\.range) == [15...45, 45...75, 75...105])
    }

    @Test func nestingThreeDeepTakesThreeRows() {
        // Arrange
        var sections = SongSections()

        // Act: a solo, its last bars, and one bend in them
        sections.save(SongSection(name: "Solo", start: 60, end: 90), leeway: Self.bar)
        sections.save(SongSection(name: "Solo end", start: 80, end: 90), leeway: Self.bar)
        sections.save(SongSection(name: "Bend", start: 85, end: 86.5), leeway: Self.bar)

        // Assert
        #expect(Self.names(sections.rows()) == [["Solo"], ["Solo end"], ["Bend"]])
    }

    @Test func aShortSectionOfTheFormSharesTheFormsRow() {
        // Arrange: an eight-second intro before a verse, drawn wider than
        // it lasts on a narrow strip
        let sections = SongSections([
            SongSection(name: "Intro", start: 0, end: 8, isConfirmed: false),
            SongSection(name: "Verse", start: 8, end: 38, isConfirmed: false),
        ])

        // Act
        let rows = sections.rows()

        // Assert: one row, as neither lies inside the other
        #expect(Self.names(rows) == [["Intro", "Verse"]])
    }

    @Test func theSectionPlayingIsTheInnermostSavedOne() {
        // Arrange: Hard bar inside the chorus; a saved solo holding a
        // suggestion
        var sections = Self.found
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)
        sections.add(SongSection(name: "Solo", start: 110, end: 140))
        sections.add(SongSection(name: "Riff", start: 120, end: 128, isConfirmed: false))

        // Act
        let playing = [54.0, 50, 124].map { sections.section(at: $0)?.name }

        // Assert
        #expect(playing == ["Hard bar", "Chorus", "Solo"])
    }

    @Test func ofTwoSavedSectionsStartingTogetherTheShorterPlays() {
        // Arrange: the chorus confirmed, then its first bars saved
        let sections = SongSections([
            SongSection(name: "Hard bar", start: 45, end: 49),
            SongSection(name: "Chorus", start: 45, end: 75),
        ])

        // Act
        let playing = sections.section(at: 46)

        // Assert: the chorus on the upper row
        #expect(playing?.name == "Hard bar")
        #expect(Self.names(sections.rows()) == [["Chorus"], ["Hard bar"]])
    }

    @Test func aSectionStartingWhereAnotherEndsIsTheOnePlayingThere() {
        // Arrange: a saved verse ending where a suggested chorus starts
        let sections = SongSections([
            SongSection(name: "Verse", start: 15, end: 45),
            SongSection(name: "Chorus", start: 45, end: 75, isConfirmed: false),
        ])

        // Act: as a click on the chorus plays from its start
        let playing = sections.section(at: 45)

        // Assert
        #expect(playing?.name == "Chorus")
    }

    @Test func withNoBandNamedNextAndPreviousGoByStartsAcrossRows() {
        // Arrange: Hard bar inside the chorus, and its first bars
        var sections = Self.found
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)
        sections.save(SongSection(name: "Way in", start: 45, end: 49), leeway: Self.bar)

        // Act
        let next = sections.section(after: nil, at: 40)
        let back = sections.section(before: nil, at: 60)

        // Assert: in song order across the rows, the longer first where
        // two start together
        #expect(next?.name == "Chorus")
        #expect(back?.name == "Hard bar")
        #expect(
            sections.all.map(\.name) == ["Verse", "Chorus", "Way in", "Hard bar", "Verse"])
    }

    @Test func aPartLiesInsideTheOneAroundItOrAcrossWhereTwoMeet() throws {
        // Arrange
        var sections = Self.found
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)
        sections.save(SongSection(name: "Into Chorus", start: 43, end: 47), leeway: Self.bar)
        let hardBar = try #require(sections.all.first { $0.name == "Hard bar" })
        let into = try #require(sections.all.first { $0.name == "Into Chorus" })

        // Act
        let settings = [hardBar, into, Self.chorus].map(sections.setting)

        // Assert: the one across names both it lies across; the form, none
        #expect(
            settings == [.inside([Self.chorus]), .across([Self.firstVerse, Self.chorus]), nil])
    }

    @Test func theSectionsUnderAMomentPutTheOnePlayingFirst() {
        // Arrange: Hard bar inside the chorus
        var sections = Self.found
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)

        // Act
        let under = sections.holding(54).map(\.name)

        // Assert
        #expect(under == ["Hard bar", "Chorus"])
    }

    @Test func nextAndPreviousReachEveryBandTwoSharingAStartIncluded() throws {
        // Arrange: the chorus, its first bars, and a hard bar in it
        var sections = Self.found
        sections.save(SongSection(name: "Way in", start: 45, end: 49), leeway: Self.bar)
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)
        let chorus = try #require(sections.all.first { $0.id == Self.chorus.id })
        let wayIn = try #require(sections.all.first { $0.name == "Way in" })

        // Act
        let next = sections.section(after: chorus, at: 45)
        let nextAgain = sections.section(after: wayIn, at: 45.5)
        let back = sections.section(before: wayIn, at: 45)

        // Assert: band by band, the longer first where two start together
        #expect(next?.name == "Way in")
        #expect(nextAgain?.name == "Hard bar")
        #expect(back?.name == "Chorus")
    }

    @Test func nextReachesABandStartingAHairAfterTheOneNamed() throws {
        // Arrange: the chorus's first bars, saved a few milliseconds after
        // it starts, as a start read back from a file can be
        var sections = Self.found
        sections.save(SongSection(name: "Way in", start: 45.004, end: 49), leeway: Self.bar)
        let chorus = try #require(sections.all.first { $0.id == Self.chorus.id })

        // Act
        let next = sections.section(after: chorus, at: 45)

        // Assert: as two starting together, not skipped
        #expect(next?.name == "Way in")
    }

    @Test func previousGoesBackToTheBandPlayingThenToTheOneBefore() throws {
        // Arrange: the chorus's first bars, and a hard bar in it
        var sections = Self.found
        sections.save(SongSection(name: "Way in", start: 45, end: 49), leeway: Self.bar)
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)
        let hardBar = try #require(sections.all.first { $0.name == "Hard bar" })

        // Act
        let fromInside = sections.section(before: hardBar, at: 54)
        let fromItsStart = sections.section(before: hardBar, at: 52)

        // Assert
        #expect(fromInside?.name == "Hard bar")
        #expect(fromItsStart?.name == "Way in")
    }

    @Test func aPartNamesEachSectionItLiesInsideTheInnermostFirst() throws {
        // Arrange: a bend in the solo's last bars
        var sections = SongSections()
        sections.save(SongSection(name: "Solo", start: 60, end: 90), leeway: Self.bar)
        sections.save(SongSection(name: "Solo end", start: 80, end: 90), leeway: Self.bar)
        sections.save(SongSection(name: "Bend", start: 85, end: 86.5), leeway: Self.bar)
        let bend = try #require(sections.all.first { $0.name == "Bend" })

        // Act
        let setting = sections.setting(of: bend)

        // Assert
        guard case .inside(let around) = setting else {
            Issue.record("Bend lies inside \(String(describing: setting))")
            return
        }
        #expect(around.map(\.name) == ["Solo end", "Solo"])
    }

    @Test func ofTwoSavedSectionsMeetingByLittleTheLaterPlaysWhateverTheirLengths() {
        // Arrange: the chorus saved with a bar before it, over the verse's
        // end: once longer than the verse, once shorter
        let verse = SongSection(name: "Verse", start: 10, end: 30)
        let longer = SongSections([verse, SongSection(name: "Chorus", start: 28, end: 50)])
        let shorter = SongSections([verse, SongSection(name: "Chorus", start: 28, end: 45)])

        // Act
        let playing = [longer, shorter].map { $0.section(at: 29)?.name }

        // Assert
        #expect(playing == ["Chorus", "Chorus"])
    }

    @Test func theFormsSectionIsTheOutermostThere() {
        // Arrange: Hard bar inside the chorus
        var sections = Self.found
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)

        // Act
        let form = sections.formSection(at: 54)

        // Assert
        #expect(form?.name == "Chorus")
    }

    @Test func theFormsSectionIsNeverASpanSavedOverSeveral() {
        // Arrange: the verse and chorus saved as one, and two spots in the
        // chorus
        var sections = Self.found
        sections.save(SongSection(name: "Verse and chorus", start: 15, end: 75), leeway: Self.bar)
        sections.save(SongSection(name: "Way in", start: 45, end: 49), leeway: Self.bar)
        sections.save(SongSection(name: "Hard bar", start: 52, end: 56), leeway: Self.bar)

        // Act
        let form = [30.0, 54].map { sections.formSection(at: $0)?.name }

        // Assert: the verse and the chorus, the chorus's spots no span
        #expect(form == ["Verse", "Chorus"])
    }
}
