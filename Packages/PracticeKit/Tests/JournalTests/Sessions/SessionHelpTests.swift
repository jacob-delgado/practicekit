import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song" names in these tests.
private let theSong = SongID()

@MainActor
struct SessionHelpTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static func session(_ journal: Journal, _ person: Person) throws -> PracticeSession {
        try journal.startSession(
            for: person, song: theSong, steps: [(.song, 10)], at: noon)
    }

    @Test func eachTimeHelpAppearsItsReasonIsKeptWithTheSuggestionsTaken() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)

        // Act: three misses, one suggestion taken; then tense, nothing taken
        try journal.recordHelpShown(.missesInARow, in: session, at: Self.noon)
        try journal.recordHelpTaken(.slowDownBy, slowDownShare: 0.1, in: session, at: Self.noon + 5)
        try journal.recordHelpShown(.tense, in: session, at: Self.noon + 60)

        // Assert
        #expect(
            try journal.help(in: session) == [
                HelpEpisode(reason: "Three misses in a row", taken: ["Slow down 10 BPM."]),
                HelpEpisode(reason: "Feeling tense", taken: []),
            ])
    }

    @Test(arguments: [
        (
            ["Slow down 10 BPM.", "Loop the hardest bars."],
            "Help: Three misses in a row. Tried: Slow down 10 BPM. Loop the hardest bars."
        ),
        ([], "Help: Three misses in a row. Nothing tried."),
    ])
    func helpSaysWhyItAppearedAndWhatWasTried(taken: [String], line: String) {
        // Arrange
        let episode = HelpEpisode(reason: "Three misses in a row", taken: taken)

        // Act
        let said = episode.line

        // Assert
        #expect(said == line)
    }

    @Test func aSlowDownsAmountIsKeptOnlyWithSlowingDownBy() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)

        try journal.recordHelpShown(.missesInARow, in: session, at: Self.noon)

        // Act
        try journal.recordHelpTaken(
            .slowDownBy, slowDownShare: 0.08, in: session, at: Self.noon + 1)
        try journal.recordHelpTaken(
            .hearItFirst, slowDownShare: 0.08, in: session, at: Self.noon + 2)

        // Assert: the amount read with slowing down, and kept with it alone
        #expect(
            try journal.help(in: session).flatMap(\.taken) == [
                "Slow down 8 BPM.", "Hear it first, then try again.",
            ])
        #expect(try journal.invariantViolations() == [])
    }

    /// A slow-down keeps its share of full speed, so its BPM reads anew
    /// once the song's tempo is corrected, and reads none while the song
    /// has no tempo.
    @Test func aSlowDownsBPMReadsAgainstTheSongsFullSpeedNow() throws {
        // Arrange: slowing down by a tenth of a song at 100 BPM
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)
        try journal.recordHelpShown(.missesInARow, in: session, at: Self.noon)
        try journal.recordHelpTaken(.slowDownBy, slowDownShare: 0.1, in: session, at: Self.noon)
        let before = try journal.help(in: session).flatMap(\.taken)

        // Act
        try journal.confirmTempo(50, ofSong: theSong)

        // Assert
        #expect(before == ["Slow down 10 BPM."])
        #expect(try journal.help(in: session).flatMap(\.taken) == ["Slow down 5 BPM."])
    }

    @Test func aSlowDownOnASongWithNoTempoSaysItsShareOfFullSpeed() throws {
        // Arrange: a song no one has found or set a tempo for
        let journal = try Journal.inMemory()
        try journal.begin(
            FoundSong(
                id: theSong, title: "A song", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: nil))
        try journal.finish(theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)
        try journal.recordHelpShown(.missesInARow, in: session, at: Self.noon)

        // Act
        try journal.recordHelpTaken(.slowDownBy, slowDownShare: 0.1, in: session, at: Self.noon)

        // Assert
        #expect(try journal.help(in: session).flatMap(\.taken) == ["Slow down 10%."])
    }

    @Test func aSlowDownWithNoShareKeptSaysSlowDownAlone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)

        try journal.recordHelpShown(.missesInARow, in: session, at: Self.noon)

        // Act: taken while the song's full speed wasn't known
        try journal.recordHelpTaken(.slowDownBy, in: session, at: Self.noon + 1)

        // Assert
        #expect(try journal.help(in: session).flatMap(\.taken) == ["Slow down."])
    }

    @Test func helpTakenIsListedWithWhenForAPersonsDays() throws {
        // Arrange: Sam takes two suggestions; Alex one
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let session = try Self.session(journal, sam)
        try journal.recordHelpTaken(.slowDownBy, slowDownShare: 0.1, in: session, at: Self.noon)
        try journal.recordHelpTaken(.dropYourShoulders, in: session, at: Self.noon + 60)
        try journal.recordHelpTaken(.slowDown, in: try Self.session(journal, alex), at: Self.noon)

        // Act
        let taken = try journal.helpTaken(
            for: sam, in: DateInterval(start: Self.noon - 1, duration: 3_600))

        // Assert: Sam's, oldest first, each with its time
        #expect(
            taken == [
                TakenHelp(suggestion: .slowDownBy, at: Self.noon),
                TakenHelp(suggestion: .dropYourShoulders, at: Self.noon + 60),
            ])
    }

    @Test func aSessionsHelpGoesWithItsPerson() async throws {
        // Arrange: help shown and taken in a session each
        let journal = try Journal.inMemory(knowing: theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            let session = try Self.session(journal, person)
            try journal.recordHelpShown(.stuck, in: session, at: Self.noon)
            try journal.recordHelpTaken(.findWhatBreaks, in: session, at: Self.noon + 5)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone remain
        #expect(try journal.rowCounts()["HelpShown"] == 1)
        #expect(try journal.rowCounts()["HelpTaken"] == 1)
    }

    /// Help whose write was rolled back is no episode of the session's,
    /// so no report tells of it: the store kept none.
    @Test func helpWhoseWriteWasRolledBackIsNoEpisode() throws {
        // Arrange: three misses kept
        let store = RefusingStore()
        let journal = try store.journal()
        try journal.know(theSong)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)
        try journal.recordHelpShown(.missesInARow, in: session, at: Self.noon)

        // Act: a slow-down taken, then tense, each refused
        store.refusing {
            try journal.recordHelpTaken(
                .slowDownBy, slowDownShare: 0.1, in: session, at: Self.noon + 5)
        }
        store.refusing { try journal.recordHelpShown(.tense, in: session, at: Self.noon + 60) }

        // Assert
        #expect(
            try journal.help(in: session) == [
                HelpEpisode(reason: "Three misses in a row", taken: [])
            ])
    }
}
