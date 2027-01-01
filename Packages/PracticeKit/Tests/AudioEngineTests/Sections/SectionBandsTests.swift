import AudioEngine
import CoreGraphics
import PracticeVocabulary
import Testing

/// Where a narrow strip draws a song's bands: each keeps the narrowest
/// band's length where a neighbor on its row can give it, and each says
/// at least a letter.
struct SectionBandsTests {
    /// Where `sections`, one row of a 200-second song, are drawn on a
    /// strip 200 points wide, a point a second, each letter 7 points, the
    /// sections `rigB` names playing Rig B.
    private static func placing(
        _ sections: [SongSection], rigB: Set<String> = []
    ) -> [BandPlace] {
        let placed = SectionBands.placing(
            [sections], width: 200, duration: 200,
            title: { section in
                rigB.contains(section.name)
                    ? BandTitle(name: section.name, kept: " · Rig B", keptInLetters: "·B")
                    : BandTitle(name: section.name)
            },
            measure: { CGFloat($0.count * 7) })
        return sections.compactMap { placed[$0.id] }
    }

    /// `name`'s band `length` points long between two with no room beside
    /// it for a flag.
    private static func hemmedIn(
        _ name: String, length: Double, rigB: Bool = false
    ) throws
        -> BandPlace
    {
        let sections = [
            SongSection(name: name, start: 0, end: length),
            SongSection(name: "Pre", start: length, end: length + 24),
            SongSection(name: "Verse", start: length + 24, end: 200),
        ]
        return try #require(Self.placing(sections, rigB: rigB ? [name] : []).first)
    }

    @Test func aShortBandKeepsItsLengthAndTheNextStartsLater() {
        // Arrange: a 4-second intro before a verse 56 seconds long
        let sections = [
            SongSection(name: "Intro", start: 0, end: 4),
            SongSection(name: "Verse", start: 4, end: 60),
            SongSection(name: "Chorus", start: 60, end: 200),
        ]

        // Act
        let placed = Self.placing(sections)

        // Assert: the intro 24 points long, the verse from there to its end
        #expect(placed.map(\.x) == [0, 24, 60])
        #expect(placed.map(\.length) == [24, 36, 140])
    }

    @Test func theNextBandGivesUpOnlyWhatItHasPastTheNarrowest() {
        // Arrange: a 4-second intro before a pre-chorus 30 seconds long
        let sections = [
            SongSection(name: "Intro", start: 0, end: 4),
            SongSection(name: "Pre", start: 4, end: 34),
            SongSection(name: "Verse", start: 34, end: 200),
        ]

        // Act
        let placed = Self.placing(sections)

        // Assert: the pre-chorus 24 points long, the intro the 10 left
        #expect(placed.map(\.x) == [0, 10, 34])
        #expect(placed.map(\.length) == [10, 24, 166])
    }

    @Test func aShortBandAtTheStripsEndStartsEarlier() {
        // Arrange: a 10-second outro, the song's last
        let sections = [
            SongSection(name: "Verse", start: 0, end: 190),
            SongSection(name: "Outro", start: 190, end: 200),
        ]

        // Act
        let placed = Self.placing(sections)

        // Assert: the outro 24 points long, ending at the strip's end
        #expect(placed.map(\.x) == [0, 176])
        #expect(placed.map(\.length) == [176, 24])
    }

    /// A band's letters keep 4 points each side, clear of its outline,
    /// which a playing band draws 2 points wide across its edge.
    @Test func aBandsLettersKeepClearOfItsOutline() throws {
        // Arrange: a 28-second intro between bands with no room for a
        // flag: "Int" is 21 points, 7 short of the band
        let sections = [
            SongSection(name: "Intro", start: 0, end: 28),
            SongSection(name: "Pre", start: 28, end: 52),
            SongSection(name: "Verse", start: 52, end: 200),
        ]

        // Act
        let intro = try #require(Self.placing(sections).first)

        // Assert: fewer letters, as "Int" would leave only 3.5 points a side
        #expect(intro.length == 28)
        #expect(intro.name == .letters("In"))
    }

    /// A suggested band's letters keep the "?" only where two letters or
    /// more fit with it: "I?" reads as the I chord, so "In" comes first,
    /// the dashes saying it's a suggestion.
    @Test(arguments: [(28.0, "In"), (30.0, "In?")])
    func aSuggestedBandIsNeverCutToOneLetterToKeepItsMark(
        length: Double, letters: String
    ) throws {
        // Arrange: a suggested intro between bands with no room for a flag
        let sections = [
            SongSection(name: "Intro", start: 0, end: length, isConfirmed: false),
            SongSection(name: "Pre", start: length, end: length + 24),
            SongSection(name: "Verse", start: length + 24, end: 200),
        ]

        // Act
        let intro = try #require(Self.placing(sections).first)

        // Assert
        #expect(intro.name == .letters(letters))
    }

    /// A name cut short says so, "In…", as "In" or "Int" reads as a
    /// word.
    @Test func aCutNameKeepsItsEllipsis() throws {
        // Arrange: "In…" and "Int" both fit a 32-point band's 24 points
        let length = 32.0

        // Act
        let intro = try Self.hemmedIn("Intro", length: length)

        // Assert
        #expect(intro.name == .letters("In…"))
    }

    /// A band playing a rig cuts its name first and keeps the rig whole
    /// inside it, "Guitar… · Rig B", where three letters and "…" fit
    /// with it; never the rig cut, "Guitar Solo · Ri…".
    @Test(arguments: [
        (110.0, BandPlace.Name.inside("Guitar Solo · Rig B")), (90, .letters("Guitar So·B")),
    ])
    func aBandCutsItsNameBeforeItsRig(length: Double, name: BandPlace.Name) throws {
        // Act
        let solo = try Self.hemmedIn("Guitar Solo", length: length, rigB: true)

        // Assert
        #expect(solo.name == name)
    }

    /// A band too narrow for its rig whole keeps it in its letters, "So·B".
    @Test(arguments: [(48.0, "Sol·B"), (38, "So·B"), (30, "S·B")])
    func aNarrowBandKeepsItsRigInItsLetters(length: Double, letters: String) throws {
        // Act
        let solo = try Self.hemmedIn("Solo", length: length, rigB: true)

        // Assert
        #expect(solo.name == .letters(letters))
    }

    @Test func aBandWithNoRoomForALetterStillShowsItsFirst() throws {
        // Arrange: a 4-second intro before a pre-chorus with nothing to
        // give, and a verse with no room beside it for a flag
        let sections = [
            SongSection(name: "Intro", start: 0, end: 4),
            SongSection(name: "Pre", start: 4, end: 28),
            SongSection(name: "Verse", start: 28, end: 200),
        ]

        // Act
        let intro = try #require(Self.placing(sections).first)

        // Assert: its first letter, clipped to the band
        #expect(intro.length == 4)
        #expect(intro.name == .letters("I"))
    }
}
