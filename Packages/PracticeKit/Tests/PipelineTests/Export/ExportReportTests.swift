import Pipeline
import Testing

struct ExportReportTests {
    @Test func mixesMadeAreCountedAcrossSongs() {
        // Arrange
        var report = ExportReport()

        // Act
        report.add(filesMade: 8)
        report.add(filesMade: 4)

        // Assert
        #expect(report.summary == "Made 12 mixes.")
    }

    @Test func nothingMadeAndNothingWrongMeansEveryMixWasThere() {
        // Arrange
        var report = ExportReport()

        // Act
        report.add(filesMade: 0)

        // Assert
        #expect(report.summary == "Every mix was already there.")
    }

    @Test(arguments: [
        (0, "Stopped before any mixes were made."), (1, "Stopped after making 1 mix."),
        (3, "Stopped after making 3 mixes."),
    ])
    func aStoppedExportSaysSo(made: Int, summary: String) {
        // Arrange
        var report = ExportReport()
        report.add(filesMade: made)

        // Act
        report.stop()

        // Assert
        #expect(report.summary == summary)
    }

    @Test func aSongThatFailsIsListedAndTheRestStillCount() {
        // Arrange
        var report = ExportReport()

        // Act
        report.add(problem: "Harbor Road could not be exported.")
        report.add(filesMade: 8)

        // Assert
        #expect(report.summary == "Made 8 mixes.")
        #expect(report.problems == ["Harbor Road could not be exported."])
    }

    @Test func whenEverySongFailsNothingIsSaidToBeThere() {
        // Arrange
        var report = ExportReport()

        // Act
        report.add(problem: "Harbor Road could not be exported.")

        // Assert
        #expect(report.summary == "No mixes were made.")
    }

    /// Mixes renamed for a song's tempo now are said apart from those
    /// made: they weren't made again, and only their names gave the old
    /// tempo.
    @Test(arguments: [
        (0, 1, "Renamed 1 mix for the song's tempo now."),
        (0, 3, "Renamed 3 mixes for the song's tempo now."),
        (4, 3, "Made 4 mixes, and renamed 3 for the song's tempo now."),
    ])
    func mixesRenamedForTheirSongsTempoAreSaidApart(made: Int, renamed: Int, summary: String) {
        // Arrange
        var report = ExportReport()

        // Act
        report.add(filesMade: made)
        report.add(filesRenamed: renamed)

        // Assert
        #expect(report.summary == summary)
    }
}
