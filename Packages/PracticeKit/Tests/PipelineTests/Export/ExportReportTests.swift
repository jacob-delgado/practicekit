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

    /// An export that made nothing, but left a song's mixes without its
    /// artwork, never says every mix was there as it should be, nor that
    /// none was made, which reads as a failure: no new one was needed,
    /// and the note says what is missing.
    @Test func nothingMadeButSomethingToKnowSaysNoNewMixesWereNeeded() {
        // Arrange
        var report = ExportReport()

        // Act
        report.add(coverLeftOutOf: "Harbor Road", because: .notAPicture)

        // Assert
        #expect(report.summary == "No new mixes were needed.")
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

    /// What an export did beside giving mixes their song's new artwork,
    /// and what its end says.
    struct GivenArtwork: Sendable {
        let made: Int
        var renamed = 0
        var stopped = false
        let given: Int
        let summary: String
    }

    private static let givenArtworkSaid = [
        GivenArtwork(made: 0, given: 1, summary: "Gave 1 mix the new artwork."),
        GivenArtwork(made: 0, given: 12, summary: "Gave 12 mixes the new artwork."),
        GivenArtwork(made: 4, given: 12, summary: "Made 4 mixes. Gave 12 mixes the new artwork."),
        GivenArtwork(
            made: 4, renamed: 3, given: 12,
            summary: "Made 4 mixes, and renamed 3 for the song's tempo now. Gave 12 mixes the new "
                + "artwork."),
        GivenArtwork(
            made: 4, stopped: true, given: 2,
            summary: "Gave 2 mixes the new artwork. Stopped after making 4 mixes."),
        GivenArtwork(
            made: 0, stopped: true, given: 3,
            summary: "Gave 3 mixes the new artwork. Stopped before any mixes were made."),
    ]

    /// Mixes given their song's new artwork are said as done, after what
    /// else the export did, nothing made of them again; or, stopped,
    /// before the stop, as it ends what was done.
    @Test(arguments: givenArtworkSaid)
    func mixesGivenNewArtworkAreSaid(export: GivenArtwork) {
        // Arrange
        var report = ExportReport()
        report.add(filesMade: export.made)
        report.add(filesRenamed: export.renamed)
        if export.stopped { report.stop() }

        // Act
        report.add(filesGivenArtwork: export.given)

        // Assert
        #expect(report.summary == export.summary)
    }

    /// Mixes that couldn't take their song's new artwork are named, up to
    /// three, with what to do: Export Again tries them again, as they are
    /// still older than it, and a mix it never can is likely locked,
    /// which Finder undoes.
    @Test(
        arguments: [
            (
                ["Harbor Road - guitar only.m4a"],
                "Harbor Road's mix “Harbor Road - guitar only.m4a” doesn't have the new artwork, "
                    + "as it couldn't be changed. Click Export Again to try once more. If it still "
                    + "can't be, it may be locked: select it in Finder, choose File › Get Info, "
                    + "and turn off Locked."
            ),
            (
                ["A.m4a", "B.m4a", "C.m4a", "D.m4a"],
                "Harbor Road's mixes “A.m4a”, “B.m4a”, “C.m4a”, and 1 more don't have the new "
                    + "artwork, as they couldn't be changed. Click Export Again to try once more. "
                    + "If they still can't be, they may be locked: select them in Finder, choose "
                    + "File › Get Info, and turn off Locked."
            ),
        ] as [([String], String)])
    func mixesThatCouldntTakeTheNewArtworkAreNamed(mixes: [String], note: String) {
        // Arrange
        var report = ExportReport()

        // Act
        report.add(artworkNotPutOn: mixes, of: "Harbor Road")

        // Assert
        #expect(report.notes == [note])
        #expect(report.filesNotGivenArtwork == mixes.count)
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

    /// Mixes of several songs renamed are said renamed for their song's
    /// tempo, never "the song's", which names none of them.
    @Test func mixesOfSeveralSongsRenamedAreSaidForTheirSongsTempo() {
        // Arrange
        var report = ExportReport()

        // Act
        report.add(filesRenamed: 8)
        report.add(filesRenamed: 0)
        report.add(filesRenamed: 4)

        // Assert
        #expect(report.summary == "Renamed 12 mixes for their song's tempo now.")
    }

    /// An export of several songs says "their song's", as its sheet did,
    /// even where only one song's mixes were renamed.
    @Test func mixesRenamedInAnExportOfSeveralSongsAreSaidForTheirSongsTempo() {
        // Arrange
        var report = ExportReport(songsExported: 3)

        // Act
        report.add(filesRenamed: 4)

        // Assert
        #expect(report.summary == "Renamed 4 mixes for their song's tempo now.")
    }
}
