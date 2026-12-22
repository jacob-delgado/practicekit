import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// How each shared session and lesson felt, as a reviewer reads it.
@MainActor
struct ReportFeelingTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A package in the temporary folder, removed by the caller.
    private static func package() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "FeelingReport-\(UUID().uuidString).practicekit")
    }

    /// Sam's week, one session and Monday's lesson rated `feeling`,
    /// written to `package`.
    private static func write(felt feeling: PracticeSession.Feeling, to package: URL) throws {
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: monday)
        try journal.end(
            session, as: .finished, at: monday + 300,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: []))
        try journal.rate(session, feeling: feeling, note: "")
        try journal.rateLesson(on: monday, for: sam, feeling: feeling, note: "")
        try PracticeReport.make(from: journal, for: sam, in: week).write(to: package)
    }

    @Test(arguments: PracticeSession.Feeling.allCases)
    func aSessionsAndALessonsFeelingAreSharedAsThey(_ feeling: PracticeSession.Feeling) throws {
        // Arrange
        let package = Self.package()
        defer { try? FileManager.default.removeItem(at: package) }

        // Act
        try Self.write(felt: feeling, to: package)

        // Assert
        let read = try PracticeReport.read(from: package)
        #expect(read.sessions.first?.feeling == feeling)
        #expect(read.lessons.first?.feeling == feeling)
    }

    @Test func aFeelingThisVersionDoesntKnowStillOpensTheReport() throws {
        // Arrange: a report from a newer version, rated a way this one has
        // no name for
        let package = Self.package()
        defer { try? FileManager.default.removeItem(at: package) }
        try Self.write(felt: .tooHard, to: package)
        let file = package.appending(path: "report.json")
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        func unknown(_ items: Any?) -> [[String: Any]]? {
            (items as? [[String: Any]])?.map { item in
                var item = item
                item["feeling"] = "exhausting"
                return item
            }
        }
        json["sessions"] = unknown(json["sessions"])
        json["lessons"] = unknown(json["lessons"])
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try PracticeReport.read(from: package)

        // Assert: the session and the lesson, their feeling not known
        #expect(read.sessions.count == 1)
        #expect(read.sessions.first?.feeling == nil)
        #expect(read.lessons.count == 1)
        #expect(read.lessons.first?.feeling == nil)
    }
}
