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
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, song: songA, steps: [(.song, 10)],
            at: Self.monday)
        try journal.recordHelpShown(
            "Three misses in a row", in: session, for: sam, at: Self.monday + 60)
        try journal.recordHelpTaken(
            "Slow down 10 BPM.", in: session, for: sam, at: Self.monday + 70)
        try journal.recordHelpShown("Stuck", in: session, for: sam, at: Self.monday + 300)
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)
        let package = Self.package()
        defer { try? FileManager.default.removeItem(at: package) }

        // Act: shared, and opened
        try PracticeReport.make(from: journal, for: sam, in: Self.week).write(to: package)
        let opened = try PracticeReport.read(from: package)

        // Assert
        #expect(
            opened.sessions.first?.help?.map(\.line) == [
                "Help: Three misses in a row. Tried: Slow down 10 BPM.",
                "Help: Stuck. Nothing tried.",
            ])
    }

    @Test func aReportFromBeforeHelpWasKeptStillOpens() throws {
        // Arrange: report.json without its sessions' help
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, song: songA, steps: [(.song, 10)],
            at: Self.monday)
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 0)
        let package = Self.package()
        defer { try? FileManager.default.removeItem(at: package) }
        try PracticeReport.make(from: journal, for: sam, in: Self.week).write(to: package)
        let file = package.appending(path: "report.json")
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["sessions"] = (json["sessions"] as? [[String: Any]])?.map { session in
            var session = session
            session["help"] = nil
            return session
        }
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try PracticeReport.read(from: package)

        // Assert: the session, its help not known
        #expect(read.sessions.count == 1)
        #expect(read.sessions.first?.help == nil)
    }
}
