import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The help each session took, as a teacher reads it in a report.
@MainActor
struct ReportHelpTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A package in the temporary folder, removed by the caller.
    private static func package() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "HelpReport-\(UUID().uuidString).practicekit")
    }

    @Test func aSessionSaysEachTimeHelpAppearedAndWhatWasTried() throws {
        // Arrange: three misses and a suggestion taken; then stuck, nothing
        // taken
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: Self.monday)
        try journal.recordHelpShown(.missesInARow, in: session, at: Self.monday + 60)
        try journal.recordHelpTaken(
            .slowDownBy, slowDownShare: 0.1, in: session, at: Self.monday + 70)
        try journal.recordHelpShown(.stuck, in: session, at: Self.monday + 300)
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)
        let package = Self.package()
        defer { try? FileManager.default.removeItem(at: package) }

        // Act: shared, and opened
        try PracticeReport.make(from: journal, for: sam, in: Self.week).write(to: package)
        let opened = try PracticeReport.read(from: package)

        // Assert
        #expect(
            opened.sessions.first?.help.map(\.line) == [
                "Help: Three misses in a row. Tried: Slow down 10 BPM.",
                "Help: Stuck. Nothing tried.",
            ])
    }
}
