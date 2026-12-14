import Foundation
import Reports
import Testing

/// The name a report is saved or shared under.
struct ReportFileNameTests {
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
}
