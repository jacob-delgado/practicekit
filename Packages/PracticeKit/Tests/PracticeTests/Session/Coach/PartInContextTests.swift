import Practice
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()

/// A part marked inside another, played in context: clean runs over the
/// section around it count for it, and once it holds on its own, the
/// coach steps the person back out through each section around it to the
/// whole song.
struct PartInContextTests {
    private static let wholeHarborRoad = SongFocus.whole(harborRoad)

    /// A solo, its last bars, and a bend in them.
    private static let solo = SongSections([
        SongSection(id: .chorus, name: "Solo", start: 60, end: 90),
        SongSection(id: .chorus2, name: "Solo end", start: 80, end: 90),
        SongSection(id: .riff, name: "Bend", start: 85, end: 86.5),
    ])
    private static let bend = PlayedStretch.section(id: .riff, name: "Bend", loop: 83...89)

    @Test func aPartNestedTwoDeepStepsOutThroughEachSectionAroundIt() {
        // Arrange
        var coach = RepCoach(for: .song(Self.wholeHarborRoad))
        coach.record(.miss)

        // Act
        for _ in 1...5 { coach.record(.clean, over: Self.bend) }

        // Assert
        #expect(
            coach.heldPassageLine(atBPM: 72, among: Self.solo)
                == "5 clean in a row on Bend alone at 72 BPM. Now play it from the bar before it into the bar after, then all of Solo end, then all of Solo, then the whole song at 72."
        )
    }

    @Test func aSpotAcrossWhereTwoMeetStepsOutFromOneIntoTheOther() {
        // Arrange: the way into the chorus, across where the verse meets it
        let sections = SongSections([
            SongSection(id: .verse, name: "Verse", start: 15, end: 45, isConfirmed: false),
            SongSection(id: .chorus, name: "Chorus", start: 45, end: 75, isConfirmed: false),
            SongSection(id: .riff, name: "Into Chorus", start: 43, end: 47),
        ])
        var coach = RepCoach(for: .song(Self.wholeHarborRoad))
        coach.record(.miss)

        // Act
        for _ in 1...5 {
            coach.record(.clean, over: .section(id: .riff, name: "Into Chorus", loop: 41...49))
        }

        // Assert
        #expect(
            coach.heldPassageLine(atBPM: 72, among: sections)
                == "5 clean in a row on Into Chorus alone at 72 BPM. Now play it from the bar before it into the bar after, then from Verse into Chorus, then the whole song at 72."
        )
    }

    @Test func aSpanSavedOverSeveralSectionsIsNoWayOut() {
        // Arrange: a riff in the chorus, the way into it, and the verse and
        // chorus saved as one
        let sections = SongSections([
            SongSection(id: .verse, name: "Verse", start: 15, end: 45, isConfirmed: false),
            SongSection(id: .chorus, name: "Chorus", start: 45, end: 75, isConfirmed: false),
            SongSection(id: .bridge, name: "Verse and chorus", start: 15, end: 75),
            SongSection(id: .intro, name: "Into Chorus", start: 43, end: 47),
            SongSection(id: .riff, name: "Riff", start: 52, end: 56),
        ])

        // Act
        let fromTheRiff = sections.wayOut(from: .riff)
        let fromTheWayIn = sections.wayOut(from: .intro)

        // Assert: back out through the form, never "all of Verse and chorus"
        #expect(fromTheRiff == "all of Chorus")
        #expect(fromTheWayIn == "from Verse into Chorus")
    }

    @Test func aPartsWayOutLoopsTheStretchItFirstStepsOutTo() throws {
        // Arrange: a riff in the chorus, and the way into it across the
        // verse's end
        let sections = SongSections([
            SongSection(id: .verse, name: "Verse", start: 15, end: 45, isConfirmed: false),
            SongSection(id: .chorus, name: "Chorus", start: 45, end: 75, isConfirmed: false),
            SongSection(id: .intro, name: "Into Chorus", start: 43, end: 47),
            SongSection(id: .riff, name: "Riff", start: 52, end: 56),
        ])

        // Act
        let fromTheRiff = try #require(sections.firstWayOut(from: .riff))
        let fromTheWayIn = try #require(sections.firstWayOut(from: .intro))
        let fromTheChorus = sections.firstWayOut(from: .chorus)

        // Assert: the chorus around the riff; the verse into the chorus,
        // a stretch of no section's, across the way in; none from the form
        #expect(fromTheRiff.part.id == .chorus)
        #expect(fromTheRiff.part.seconds == 45...75)
        #expect(fromTheRiff.title == "Loop All of Chorus")
        #expect(fromTheRiff.said == "all of Chorus")
        #expect(!sections.all.contains { $0.id == fromTheWayIn.part.id })
        #expect(fromTheWayIn.part.seconds == 15...75)
        #expect(fromTheWayIn.title == "Loop From Verse Into Chorus")
        #expect(fromTheWayIn.said == "from Verse into Chorus")
        #expect(fromTheChorus == nil)
    }

    @Test func aRepeatedPartIsNamedAsTheStepsNameIt() {
        // Arrange: two choruses of the person's, a riff in the second, and
        // a chorus found
        let sections = SongSections([
            SongSection(id: .chorusA, name: "Chorus", start: 45, end: 75),
            SongSection(id: .chorusB, name: "Chorus", start: 105, end: 135),
            SongSection(id: .riff, name: "Riff", start: 110, end: 114),
            SongSection(id: .chorus, name: "Chorus", start: 165, end: 195, isConfirmed: false),
        ])

        // Act
        let named = sections.numberedAsParts()

        // Assert: "Chorus 2" as the coach and Progress both say it
        #expect(named.all.map(\.name) == ["Chorus 1", "Chorus 2", "Riff", "Chorus"])
        #expect(named.wayOut(from: .riff) == "all of Chorus 2")
    }

    @Test func fiveCleanOverTheSectionAroundAPartPassItsStep() {
        // Arrange: the bend's step
        let bendPart = SongFocus.part(
            harborRoad, .init(id: .riff, name: "Bend", seconds: 85...86.5))
        var coach = RepCoach(for: .song(bendPart))
        coach.record(.miss)

        // Act: five clean over the solo's last bars, which hold it
        for _ in 1...5 {
            coach.record(.clean, over: .section(id: .chorus2, name: "Solo end", loop: 78...92))
        }

        // Assert: played clean in context, the bend passes, over the
        // solo's end
        #expect(coach.hasPassed)
        #expect(coach.passedOver == .section(id: .chorus2, name: "Solo end", loop: 78...92))
    }

    @Test func aPassStaysOnTheStretchItWasPassedOver() {
        // Arrange: the bend's step, passed over the bend's own loop
        let bendPart = SongFocus.part(
            harborRoad, .init(id: .riff, name: "Bend", seconds: 85...86.5))
        var coach = RepCoach(for: .song(bendPart))
        coach.record(.miss)
        for _ in 1...5 { coach.record(.clean, over: Self.bend) }

        // Act: five more clean, over the whole song
        for _ in 1...5 { coach.record(.clean, over: .wholeSong) }

        // Assert: passed over the bend, as it was
        #expect(coach.passedOver == Self.bend)
    }

    @Test func aPassOnALoopSavedAsASectionIsOnTheSection() {
        // Arrange: the bend's step, passed over a plain loop playing it
        let bendPart = SongFocus.part(
            harborRoad, .init(id: .riff, name: "Bend", seconds: 85...86.5))
        var coach = RepCoach(for: .song(bendPart))
        coach.record(.miss)
        let loop = PlayedStretchTests.loop(84...88)
        for _ in 1...5 { coach.record(.clean, over: loop) }

        // Act: the loop saved as a section
        let saved = PlayedStretch.section(id: .outro, name: "Bend lick", loop: 84...88)
        _ = coach.carryRuns(from: loop, to: saved)

        // Assert: passed over the section, whose line charts those runs
        #expect(coach.passedOver == saved)
    }

    /// A verse and a chorus found on whole seconds, the chorus heard from
    /// 0:15.3.
    private static let verseAndChorusFound = [
        SongSection(id: .verse, name: "Verse", start: 0, end: 15.3, isConfirmed: false),
        SongSection(id: .chorus, name: "Chorus", start: 15.3, end: 31.3, isConfirmed: false),
    ]

    @Test func aPartOnTheBarAChorusWasFoundJustAfterLiesInsideIt() {
        // Arrange: a hit on the chorus's first bar, from 0:15, in a solo
        // saved over the chorus and the next verse, both on bar starts
        let solo = SongSection(id: .chorus2, name: "Solo", start: 15, end: 47)
        let hit = SongSection(id: .riff, name: "Hit", start: 15, end: 17)
        let sections = SongSections(Self.verseAndChorusFound + [solo, hit])

        // Act
        let reaching = sections.suggestionsReaching(edgesLateBy: 0.5)

        // Assert: inside the chorus, then the solo, as the way out says
        #expect(insideIDs(reaching.setting(of: hit)) == [.chorus, .chorus2])
        #expect(reaching.wayOut(from: .riff) == "all of Chorus, then all of Solo")
    }

    @Test func aPartASecondBeforeWhereAChorusWasFoundIsNotInsideIt() {
        // Arrange: a hit from 0:14.3, a second before the chorus was found
        let hit = SongSection(id: .riff, name: "Hit", start: 14.3, end: 17)
        let sections = SongSections(Self.verseAndChorusFound + [hit])

        // Act
        let reaching = sections.suggestionsReaching(edgesLateBy: 0.5)

        // Assert: across the chorus's start, inside nothing
        #expect(insideIDs(reaching.setting(of: hit)) == [])
        #expect(reaching.wayOut(from: .riff) == "from Verse into Chorus")
    }

    /// The identities of the sections `setting` lies inside, the
    /// innermost first; none for any other setting.
    private func insideIDs(_ setting: SongSections.Setting?) -> [SectionID] {
        guard case .inside(let around) = setting else { return [] }
        return around.map(\.id)
    }
}
