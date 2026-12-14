import Foundation
import Journal
import Reports
import Testing

/// A report's package on disk: the name it is saved or shared under, and
/// what saving it puts there.
@MainActor
struct ReportFileTests {
    @Test(arguments: [
        // 6:49 PM on December 13 in Denver, the 14th in UTC
        ("America/Denver", 1_797_212_940.0, "Sam 2026-12-13.practicekit"),
        // 12:30 AM on December 14 in Auckland, the 13th in UTC
        ("Pacific/Auckland", 1_797_161_400.0, "Sam 2026-12-14.practicekit"),
    ])
    func aReportIsNamedForTheDayItIsWhereThePersonIs(
        zone: String, madeAt seconds: Double, name: String
    ) throws {
        // Arrange
        let timeZone = try #require(TimeZone(identifier: zone))

        // Act
        let fileName = PracticeReport.fileName(
            for: "Sam", madeAt: Date(timeIntervalSince1970: seconds), in: timeZone)

        // Assert
        #expect(fileName == name)
    }

    /// A slash would make a folder of the name's start, and a colon shows
    /// as a slash in the Finder.
    @Test(arguments: ["Sam/Alex", "Sam:Alex"])
    func aNameSavesAsOneFileWhateverThePersonsNameHoldsIt(person: String) throws {
        // Arrange: 6:49 PM on December 13 in Denver
        let denver = try #require(TimeZone(identifier: "America/Denver"))

        // Act
        let fileName = PracticeReport.fileName(
            for: person, madeAt: Date(timeIntervalSince1970: 1_797_212_940), in: denver)

        // Assert
        #expect(fileName == "Sam-Alex 2026-12-13.practicekit")
    }

    /// The person's name comes in the report, from someone else's Mac.
    @Test(arguments: ["Sam/Alex", "Sam:Alex"])
    func aReplySavesAsOneFileWhateverThePersonsNameHoldsIt(person: String) {
        // Act
        let fileName = PracticeReport.replyFileName(to: person)

        // Assert
        #expect(fileName == "Reply to Sam-Alex.practicekit")
    }

    @Test func savingOverAReportLeavesNothingOfIt() throws {
        // Arrange: a report saved with a take, then one without
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "ReportFile-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let take = folder.appending(path: "take.flac")
        try Data("a take".utf8).write(to: take)
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let week = DateInterval(start: Date(timeIntervalSince1970: 1_796_040_000), duration: 86_400)
        var first = try PracticeReport.make(from: journal, for: sam, in: week)
        let recording = PracticeReport.Recording(
            song: "Song A", recordedAt: week.start + 3_600, speed: 1)
        first.recordings = [recording]
        let package = folder.appending(path: "Sam.practicekit")
        try first.write(to: package, recordings: [recording.id: take])
        let second = try PracticeReport.make(from: journal, for: sam, in: week)

        // Act
        try second.write(to: package)

        // Assert: the second alone, the first's take gone with it
        #expect(try PracticeReport.read(from: package).id == second.id)
        #expect(
            !FileManager.default.fileExists(
                atPath: PracticeReport.file(of: recording, in: package).path(percentEncoded: false))
        )
    }
}
