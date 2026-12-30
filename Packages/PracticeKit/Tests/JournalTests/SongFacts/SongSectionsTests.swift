import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Morning Light" names in these tests.
private let morningLight = SongID()

/// A song's sections, kept in the journal for everyone, in place by their
/// identities: history names a section through a rename, a moved edge or
/// its removal.
@MainActor
struct SongSectionsTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let verse = SongSection(name: "Verse", start: 0, end: 30)
    private static let chorus = SongSection(name: "Chorus", start: 30, end: 45, isConfirmed: false)

    /// A journal that knows both songs, Sam practicing.
    private static func journal() throws -> (Journal, Person) {
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)
        return (journal, try journal.addPerson(named: "Sam", role: .student))
    }

    /// One clean run over `section` of Harbor Road, in a session of
    /// `person`'s: its step.
    @discardableResult
    private static func play(
        _ section: SongSection, by person: Person, in journal: Journal
    )
        throws -> SessionStep
    {
        let session = try journal.startSession(
            for: person, song: harborRoad, steps: [(.song, 10)], at: noon)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(speed: 0.8),
            covering: .section(id: section.id, name: section.name),
            over: RepLoop(seconds: section.range, leeway: 2), in: step, at: noon + 1)
        return step
    }

    @Test func aSongsSectionsAreKeptForEveryoneInSongOrder() throws {
        // Arrange
        let (journal, _) = try Self.journal()

        // Act
        try journal.setSections(SongSections([Self.chorus, Self.verse]), of: harborRoad)

        // Assert
        #expect(try journal.sections(of: harborRoad).all == [Self.verse, Self.chorus])
        #expect(try journal.sections(of: morningLight).all.isEmpty)
        #expect(
            try journal.sections(ofSongs: [harborRoad, morningLight]).keys.sorted {
                $0.folderName < $1.folderName
            } == [harborRoad])
    }

    @Test func aSectionChangedKeepsItsIdentityAndHistoryNamesItAsItIsNow() throws {
        // Arrange: a run over the chorus, then the chorus renamed, moved
        // and confirmed
        let (journal, sam) = try Self.journal()
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)
        let step = try Self.play(Self.chorus, by: sam, in: journal)
        var changed = Self.chorus
        (changed.name, changed.end, changed.isConfirmed) = ("Last Chorus", 50, true)

        // Act
        try journal.setSections(SongSections([Self.verse, changed]), of: harborRoad)

        // Assert
        #expect(try journal.sections(of: harborRoad).all == [Self.verse, changed])
        #expect(
            step.orderedReps.map(\.coverage) == [
                .section(id: Self.chorus.id, name: "Last Chorus")
            ])
        let named = try journal.sections(withIDs: [Self.chorus.id]).values
        #expect(named.map(\.section) == [changed])
        #expect(named.map(\.song) == [harborRoad])
    }

    @Test func aSectionNothingNamesIsDeletedOnceRemoved() throws {
        // Arrange
        let (journal, _) = try Self.journal()
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)

        // Act
        try journal.setSections(SongSections([Self.verse]), of: harborRoad)

        // Assert
        #expect(try journal.sections(of: harborRoad).all == [Self.verse])
        #expect(try journal.sections(withIDs: [Self.chorus.id]).isEmpty)
    }

    @Test func aSectionHistoryNamesIsRetiredAndHistoryStillNamesIt() throws {
        // Arrange: a run over the chorus, a step on it and a goal on it
        let (journal, sam) = try Self.journal()
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)
        try Self.play(Self.chorus, by: sam, in: journal)
        let chorus = PracticeItem.section(id: Self.chorus.id)
        _ = try journal.startSession(
            for: sam, song: harborRoad, steps: [.init(step: .song, minutes: 5, item: chorus)],
            at: Self.noon + 60)
        try journal.addGoal(
            .streak(count: 5, on: chorus), source: .person, for: sam, on: Self.noon)

        // Act
        try journal.setSections(SongSections([Self.verse]), of: harborRoad)

        // Assert: gone from the song, named by its history
        #expect(try journal.sections(of: harborRoad).all == [Self.verse])
        let named = try journal.sections(withIDs: [Self.chorus.id]).values
        #expect(named.map(\.section) == [Self.chorus])
        #expect(named.map(\.song) == [harborRoad])
        #expect(try journal.goals(for: sam, on: Self.noon).map(\.aim.item) == [chorus])
        #expect(try journal.invariantViolations().map(\.rule) == [])
    }

    @Test func aRetiredSectionThatComesBackIsOneOfTheSongsAgain() throws {
        // Arrange: the chorus, which a run names, removed
        let (journal, sam) = try Self.journal()
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)
        try Self.play(Self.chorus, by: sam, in: journal)
        try journal.setSections(SongSections([Self.verse]), of: harborRoad)

        // Act: as Undo puts it back
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)

        // Assert
        #expect(try journal.sections(of: harborRoad).all == [Self.verse, Self.chorus])
    }

    @Test func aSectionMarkedAgainByHandOverOneRetiredTakesItsIdentity() throws {
        // Arrange: the chorus, which a run names, removed
        let (journal, sam) = try Self.journal()
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)
        try Self.play(Self.chorus, by: sam, in: journal)
        try journal.setSections(SongSections([Self.verse]), of: harborRoad)
        let marked = SongSection(name: "Chorus", start: 30.5, end: 45)

        // Act: a loop a beat in saved as the chorus again
        try journal.setSections(SongSections([Self.verse, marked]), of: harborRoad, leeway: 2)

        // Assert: one chorus, its history going on, as marked now
        let sections = try journal.sections(of: harborRoad).all
        #expect(sections.map(\.id) == [Self.verse.id, Self.chorus.id])
        #expect(sections.last?.range == marked.range)
        #expect(try journal.sections(withIDs: [marked.id]).isEmpty)
        #expect(try journal.invariantViolations().map(\.rule) == [])
    }

    @Test func aSectionMarkedByHandOverNoneRetiredIsNew() throws {
        // Arrange: the chorus, which a run names, removed
        let (journal, sam) = try Self.journal()
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)
        try Self.play(Self.chorus, by: sam, in: journal)
        try journal.setSections(SongSections([Self.verse]), of: harborRoad)
        let riff = SongSection(name: "Riff", start: 34, end: 38)

        // Act: a riff inside where the chorus was
        try journal.setSections(SongSections([Self.verse, riff]), of: harborRoad, leeway: 2)

        // Assert
        #expect(try journal.sections(of: harborRoad).all.map(\.id) == [Self.verse.id, riff.id])
    }

    @Test func aSectionRetiredBeforeIsLeftAsItIsByLaterChanges() throws {
        // Arrange: the chorus retired, then the verse renamed
        let (journal, sam) = try Self.journal()
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)
        try Self.play(Self.chorus, by: sam, in: journal)
        try journal.setSections(SongSections([Self.verse]), of: harborRoad)
        var renamed = Self.verse
        renamed.name = "Verse 1"

        // Act
        try journal.setSections(SongSections([renamed]), of: harborRoad)

        // Assert: still named, not one of the song's
        #expect(try journal.sections(of: harborRoad).all == [renamed])
        #expect(try journal.sections(withIDs: [Self.chorus.id]).count == 1)
    }

    @Test func sectionsOfASongTheJournalDoesntKnowAreRefused() throws {
        // Arrange
        let (journal, _) = try Self.journal()

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setSections(SongSections([Self.verse]), of: SongID())
        }
    }

    @Test func aGoalOnAPartTheJournalDoesntKnowIsRefused() throws {
        // Arrange
        let (journal, sam) = try Self.journal()

        // Act & Assert
        #expect(throws: Journal.Failure.sectionUnknown) {
            try journal.addGoal(
                .streak(count: 5, on: .section(id: SectionID())), source: .person,
                for: sam, on: Self.noon)
        }
    }

    @Test func aRunOverASectionNoLongerThereIsARunOverItsLoop() throws {
        // Arrange: the chorus removed while nothing named it
        let (journal, sam) = try Self.journal()
        try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)
        try journal.setSections(SongSections([Self.verse]), of: harborRoad)

        // Act
        let step = try Self.play(Self.chorus, by: sam, in: journal)

        // Assert
        #expect(step.orderedReps.map(\.coverage) == [.loop])
        #expect(step.orderedReps.map(\.loop?.seconds) == [Self.chorus.range])
    }

    @Test func sectionsFoundAreKeptOnceAndNeverAgain() throws {
        // Arrange: sections found once, then every one removed
        let (journal, _) = try Self.journal()
        try journal.keepFoundSections(
            [Self.verse, Self.chorus], of: harborRoad, barSeconds: { _ in 2 })
        try journal.setSections(SongSections(), of: harborRoad)

        // Act: found again as the song opens again
        let kept = try journal.keepFoundSections(
            [Self.verse], of: harborRoad, barSeconds: { _ in 2 })

        // Assert: the person's removal stands
        #expect(!kept)
        #expect(try journal.sectionsWereFound(of: harborRoad))
        #expect(try journal.sections(of: harborRoad).all.isEmpty)
        #expect(try !journal.sectionsWereFound(of: morningLight))
    }

    @Test func noSectionsFoundStillCountsAsFound() throws {
        // Arrange
        let (journal, _) = try Self.journal()

        // Act
        try journal.keepFoundSections([], of: harborRoad, barSeconds: { _ in 2 })

        // Assert
        #expect(try journal.sectionsWereFound(of: harborRoad))
    }

    @Test func aSectionFoundAgainKeepsTheIdentityOfTheOneItMatches() throws {
        // Arrange: the person's Riff, played and then removed, so retired,
        // and their Intro still there
        let (journal, sam) = try Self.journal()
        let intro = SongSection(name: "Intro", start: 0, end: 8)
        let riff = SongSection(name: "Riff", start: 30, end: 45)
        try journal.setSections(SongSections([intro, riff]), of: harborRoad)
        try Self.play(riff, by: sam, in: journal)
        try journal.setSections(SongSections([intro]), of: harborRoad)
        let found = [
            SongSection(name: "Intro", start: 0, end: 9, isConfirmed: false),
            SongSection(name: "Chorus", start: 29, end: 46, isConfirmed: false),
            SongSection(name: "Verse", start: 50, end: 70, isConfirmed: false),
        ]

        // Act: a bar's leeway past each edge
        let kept = try journal.keepFoundSections(found, of: harborRoad, barSeconds: { _ in 2 })

        // Assert: the Intro and the Riff keep their identities, as the
        // person named them; the verse is new
        #expect(kept)
        let sections = try journal.sections(of: harborRoad).all
        #expect(sections.map(\.id) == [intro.id, riff.id, found[2].id])
        #expect(sections.map(\.name) == ["Intro", "Riff", "Verse"])
        #expect(try journal.invariantViolations().map(\.rule) == [])
    }

    @Test func aSectionFoundABeatInsideOneKeptIsThatOne() throws {
        // Arrange: the person's chorus
        let (journal, _) = try Self.journal()
        let chorus = SongSection(name: "Chorus", start: 30, end: 45)
        try journal.setSections(SongSections([Self.verse, chorus]), of: harborRoad)
        let found = [SongSection(name: "Chorus", start: 30.5, end: 44.5, isConfirmed: false)]

        // Act
        try journal.keepFoundSections(found, of: harborRoad, barSeconds: { _ in 2 })

        // Assert: no second chorus over it
        #expect(try journal.sections(of: harborRoad).all == [Self.verse, chorus])
    }

    /// Found after the person saved the chorus a second wider than the
    /// guesses: each verse found reaching under a bar into it meets its
    /// edge, kept so, and the chorus found is the person's.
    @Test func aSectionFoundBesideASavedOneMeetsItsEdge() throws {
        // Arrange: the person's chorus, a bar 2.6 seconds
        let (journal, _) = try Self.journal()
        let chorus = SongSection(name: "Chorus", start: 44, end: 76)
        try journal.setSections(SongSections([chorus]), of: harborRoad)
        let found = [
            SongSection(name: "Verse", start: 15, end: 45, isConfirmed: false),
            SongSection(name: "Chorus", start: 45, end: 75, isConfirmed: false),
            SongSection(name: "Verse", start: 75, end: 105, isConfirmed: false),
        ]

        // Act
        try journal.keepFoundSections(found, of: harborRoad, barSeconds: { _ in 2.6 })

        // Assert
        let kept = try journal.sections(of: harborRoad).all
        #expect(kept.map(\.range) == [15...44, 44...76, 76...105])
        #expect(kept.map(\.id) == [found[0].id, chorus.id, found[2].id])
    }

    /// Found after the person saved a hard bar inside the chorus: the
    /// chorus found is kept whole around it, removing nothing of theirs.
    @Test func aSectionFoundAroundAPartSavedInsideItIsKeptWhole() throws {
        // Arrange
        let (journal, _) = try Self.journal()
        let hardBar = SongSection(name: "Hard bar", start: 52, end: 56)
        try journal.setSections(SongSections([hardBar]), of: harborRoad)
        let found = [SongSection(name: "Chorus", start: 45, end: 75, isConfirmed: false)]

        // Act
        try journal.keepFoundSections(found, of: harborRoad, barSeconds: { _ in 2.6 })

        // Assert
        #expect(try journal.sections(of: harborRoad).all == [found[0], hardBar])
    }

    /// Found after the person saved a pickup into the chorus, and the
    /// chorus's last bars into the next verse's first beat: each found is
    /// kept as found, the spots beneath them.
    @Test func aSectionFoundAroundAPickupOrALandingSpotIsKeptAsFound() throws {
        // Arrange
        let (journal, _) = try Self.journal()
        let pickup = SongSection(name: "Into Chorus", start: 44.4, end: 50.2)
        let landing = SongSection(name: "Out", start: 71, end: 76)
        try journal.setSections(SongSections([pickup, landing]), of: harborRoad)
        let found = [
            SongSection(name: "Verse", start: 15, end: 45, isConfirmed: false),
            SongSection(name: "Chorus", start: 45, end: 75, isConfirmed: false),
            SongSection(name: "Verse", start: 75, end: 105, isConfirmed: false),
        ]

        // Act
        try journal.keepFoundSections(found, of: harborRoad, barSeconds: { _ in 2.6 })

        // Assert
        let kept = try journal.sections(of: harborRoad).all.filter { !$0.isConfirmed }
        #expect(kept == found)
    }

    /// Found after the person saved the middle two bars of a four-bar
    /// pre-chorus: the pre-chorus is found, the spot beneath it, not
    /// taken for it.
    @Test func aSectionFoundAroundAShortSpotIsKeptAsFound() throws {
        // Arrange
        let (journal, _) = try Self.journal()
        try journal.setSections(
            SongSections([SongSection(name: "Push", start: 62.6, end: 67.8)]), of: harborRoad)
        let found = [SongSection(name: "Pre-chorus", start: 60, end: 70.4, isConfirmed: false)]

        // Act
        try journal.keepFoundSections(found, of: harborRoad, barSeconds: { _ in 2.6 })

        // Assert
        let kept = try journal.sections(of: harborRoad).all.filter { !$0.isConfirmed }
        #expect(kept == found)
    }

    /// Found where the band slows, a bar there longer than the song's:
    /// the chorus the person saved, a long bar outside the guess, is the
    /// chorus found.
    @Test func aSectionFoundIsMatchedWithinTheBarWhereItLies() throws {
        // Arrange: the person's chorus, 2.5 seconds outside each edge
        let (journal, _) = try Self.journal()
        let chorus = SongSection(name: "Chorus", start: 42.5, end: 77.5)
        try journal.setSections(SongSections([chorus]), of: harborRoad)
        let found = [SongSection(name: "Chorus", start: 45, end: 75, isConfirmed: false)]

        // Act: a bar of 2 seconds, but 3 over the chorus
        try journal.keepFoundSections(
            found, of: harborRoad, barSeconds: { $0.lowerBound >= 40 ? 3 : 2 })

        // Assert
        #expect(try journal.sections(of: harborRoad).all == [chorus])
    }
}

extension SongSectionsTests {
    /// Sections removed after a write of one was rolled back are removed:
    /// the section it inserted is no section of the song's to delete.
    @Test func sectionsRemovedAfterAWriteRolledBackAreRemoved() throws {
        // Arrange: the verse kept, the chorus's write refused
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(harborRoad)
        try journal.setSections(SongSections([Self.verse]), of: harborRoad)
        store.refusing {
            try journal.setSections(SongSections([Self.verse, Self.chorus]), of: harborRoad)
        }

        // Act
        try journal.setSections(SongSections(), of: harborRoad)

        // Assert
        #expect(try journal.sections(of: harborRoad).all.isEmpty)
        #expect(try journal.rowCounts()["SectionRecord"] == 0)
    }
}
