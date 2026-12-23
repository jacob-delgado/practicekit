import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The rules the day summaries keep, each finding a summary broken from
/// another context, which no journal write would do: its faces, and
/// that it is what its sessions fold to.
@MainActor
struct DaySummaryRulesTests {
    /// A way to break a summary, and the rules that find it.
    enum Break: CaseIterable, Sendable, CustomTestStringConvertible {
        case songSpeedChanged, songNotPracticed, coldRunWithoutSpeed, sectionWithNoSpeed
        case sectionOfNoSong

        var testDescription: String { "\(self)" }

        /// The rules that find it, in the order the check gives them.
        var rules: [String] {
            switch self {
            case .songSpeedChanged: ["derived SongDaySummary"]
            case .songNotPracticed: ["face SongDaySummary.practiced", "derived SongDaySummary"]
            // Its facts, read as the fold gives them, have no cold run,
            // so only its face finds it.
            case .coldRunWithoutSpeed: ["face SongDaySummary.coldRun"]
            case .sectionWithNoSpeed:
                ["face SectionDaySummary.speeds", "derived SectionDaySummary"]
            case .sectionOfNoSong:
                ["derived SectionDaySummary", "song SectionDaySummary.sectionID"]
            }
        }

        /// Breaks the summary it is about in `context`.
        @MainActor
        func apply(in context: ModelContext) throws {
            let song = try #require(try context.fetch(FetchDescriptor<SongDaySummary>()).first)
            let section = try #require(
                try context.fetch(FetchDescriptor<SectionDaySummary>()).first)
            switch self {
            case .songSpeedChanged: song.setValue(forKey: \.heldSpeed, to: 0.5)
            case .songNotPracticed: song.setValue(forKey: \.practiced, to: false)
            case .coldRunWithoutSpeed: song.setValue(forKey: \.coldRunClean, to: true)
            case .sectionWithNoSpeed:
                section.setValue(forKey: \.heldSpeed, to: nil)
                section.setValue(forKey: \.fastestSpeed, to: nil)
                section.setValue(forKey: \.bestSpeed, to: nil)
            case .sectionOfNoSong: section.setValue(forKey: \.sectionID, to: UUID())
            }
        }
    }

    @Test(arguments: Break.allCases)
    func aBrokenSummaryIsFound(_ broken: Break) throws {
        // Arrange: Sam's day held at 80 over the song and its verse, its
        // summaries broken
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        try journal.know(songA)
        let verse = try journal.section("Verse", of: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        var played = DaySummaryFixture.Reps(
            step: try #require(session.orderedSteps.first), journal: journal)
        try played.reps(atBPM: [80, 80, 80, 80, 80])
        try played.reps(
            atBPM: [80, 80, 80, 80, 80], covering: .section(id: verse, name: "Verse"))
        try DaySummaryFixture.end(session, in: journal)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        try broken.apply(in: other)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == broken.rules)
    }
}
