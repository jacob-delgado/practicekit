import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// How each shared session ended, as a reviewer reads it.
@MainActor
struct ReportEndingTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A package in the temporary folder, removed by the caller.
    private static func package() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "EndingReport-\(UUID().uuidString).practicekit")
    }

    /// Sam's week, one session ended as `ending`, written to `package`.
    private static func write(
        endedAs ending: PracticeSession.Ending, to package: URL
    ) throws {
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: monday)
        try journal.end(
            session, as: ending, at: monday + 300,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: []))
        try PracticeReport.make(from: journal, for: sam, in: week).write(to: package)
    }

    @Test(arguments: PracticeSession.Ending.allCases)
    func aSessionsEndingIsSharedAsIt(_ ending: PracticeSession.Ending) throws {
        // Arrange
        let package = Self.package()
        defer { try? FileManager.default.removeItem(at: package) }

        // Act
        try Self.write(endedAs: ending, to: package)

        // Assert
        #expect(try PracticeReport.read(from: package).sessions.first?.ending == ending)
    }

    @Test func anEndingThisVersionDoesntKnowStillOpensTheReport() throws {
        // Arrange: a report from a newer version, its session ended a way
        // this one has no name for
        let package = Self.package()
        defer { try? FileManager.default.removeItem(at: package) }
        try Self.write(endedAs: .stopped, to: package)
        let file = package.appending(path: "report.json")
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["sessions"] = (json["sessions"] as? [[String: Any]])?.map { session in
            var session = session
            session["ending"] = "abandoned"
            return session
        }
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try PracticeReport.read(from: package)

        // Assert: the session, its ending not known
        #expect(read.sessions.count == 1)
        #expect(read.sessions.first?.ending == nil)
    }
}
