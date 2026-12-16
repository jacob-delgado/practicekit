import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song" names in these tests.
private let theSong = SongID()

@MainActor
struct HelpShownTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    private static func session(_ journal: Journal, _ person: Person) throws -> PracticeSession {
        try journal.startSession(
            for: person, plannedMinutes: 10, song: theSong, steps: [(.song, 10)], at: noon)
    }

    @Test func eachTimeHelpAppearsItsReasonIsKeptWithTheSuggestionsTaken() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(journal, sam)

        // Act: three misses, one suggestion taken; then tense, nothing taken
        try journal.recordHelpShown("Three misses in a row", in: session, for: sam, at: Self.noon)
        try journal.recordHelpTaken("Slow down 10 BPM.", in: session, for: sam, at: Self.noon + 5)
        try journal.recordHelpShown("Feeling tense", in: session, for: sam, at: Self.noon + 60)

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

}
