import Foundation
import Library
import Pipeline
import Testing

/// The Export Practice Mixes sheet and its export: open or closed, on the
/// choices, an export running or what it came to.
struct ExportRunTests {
    private static let folder = URL(filePath: "/Library/Harbor Road/mixes")

    /// The sheet open on its choices.
    private static func choosing() -> ExportRun {
        var run = ExportRun()
        run.open()
        return run
    }

    /// The sheet open on an export of `songs` running.
    private static func exporting(_ songs: [String] = ["Harbor Road"]) throws -> ExportRun {
        var run = choosing()
        try run.start(songs: songs)
        return run
    }

    /// The sheet open on an export of one song stopping.
    private static func stopping() throws -> ExportRun {
        var run = try exporting()
        try run.stop()
        return run
    }

    /// The sheet open on what an export of one song came to.
    private static func finished() throws -> ExportRun {
        var run = try exporting()
        run.end(with: ExportReport(), mixes: .inFolder(folder))
        return run
    }

    @Test func theSheetStartsClosed() {
        // Act
        let run = ExportRun()

        // Assert
        #expect(!run.isOpen)
        #expect(run.mode == .choosing)
    }

    @Test func theSheetOpensOnItsChoices() throws {
        // Arrange: closed on what the last export came to
        var run = try Self.finished()
        try run.close()

        // Act
        run.open()

        // Assert
        #expect(run.isOpen)
        #expect(run.mode == .choosing)
    }

    @Test func openingTheSheetDuringAnExportShowsIt() throws {
        // Arrange
        var run = try Self.exporting(["Harbor Road", "Night Drive"])
        run.reach("Night Drive", number: 2, madeBefore: 8)
        let running = run

        // Act: Export Practice Mixes chosen again
        run.open()

        // Assert: the export goes on, shown
        #expect(run == running)
    }

    @Test func openingTheSheetAsAnExportStopsShowsIt() throws {
        // Arrange
        var run = try Self.stopping()
        let stopping = run

        // Act
        run.open()

        // Assert
        #expect(run == stopping)
    }

    @Test func anEndWithNoExportShownChangesNothing() {
        // Arrange
        var run = Self.choosing()

        // Act
        run.end(with: ExportReport(), mixes: .inFolder(Self.folder))

        // Assert
        #expect(run == Self.choosing())
    }

    @Test func exportStartsOnTheFirstSongOfAll() throws {
        // Arrange
        var run = Self.choosing()

        // Act
        try run.start(songs: ["Harbor Road", "Night Drive"])

        // Assert
        #expect(run.mode == .exporting(.init(song: "Harbor Road", songNumber: 1, songCount: 2)))
    }

    @Test func exportIsRefusedWithTheSheetClosed() {
        // Arrange
        var run = ExportRun()

        // Act & Assert
        #expect(throws: ExportRun.Refusal.notChoosing) { try run.start(songs: ["Harbor Road"]) }
    }

    @Test func exportIsRefusedOffTheChoices() throws {
        // Arrange
        var running = try Self.exporting()
        var stopping = try Self.stopping()
        var ended = try Self.finished()

        // Act & Assert
        #expect(throws: ExportRun.Refusal.notChoosing) { try running.start(songs: ["Night Drive"]) }
        #expect(throws: ExportRun.Refusal.notChoosing) {
            try stopping.start(songs: ["Night Drive"])
        }
        #expect(throws: ExportRun.Refusal.notChoosing) { try ended.start(songs: ["Night Drive"]) }
    }

    @Test func eachSongAndItsMixesAreShownAsTheyCome() throws {
        // Arrange
        var run = try Self.exporting(["Harbor Road", "Night Drive"])

        // Act
        run.count(made: 8, of: 8, onSong: 1)
        run.reach("Night Drive", number: 2, madeBefore: 8)
        run.count(made: 3, of: 12, onSong: 2)

        // Assert: the second song, its own mixes counted, after the first's
        #expect(
            run.mode
                == .exporting(
                    .init(
                        song: "Night Drive", songNumber: 2, songCount: 2, done: 3, total: 12,
                        madeBefore: 8)))
    }

    /// One bar for the whole export: the mixes counted before it began,
    /// those the songs before made, and the song's own.
    @Test func theWholeExportsMixesAreCountedAcrossItsSongs() throws {
        // Arrange: 20 mixes counted, 8 of them the first song's
        var run = Self.choosing()
        try run.start(songs: ["Harbor Road", "Night Drive"], mixes: 20)
        run.count(made: 8, of: 8, onSong: 1)
        run.reach("Night Drive", number: 2, madeBefore: 8)

        // Act
        run.count(made: 3, of: 12, onSong: 2)

        // Assert
        guard case .exporting(let progress) = run.mode else {
            Issue.record("Not exporting: \(run.mode)")
            return
        }
        #expect(progress.mixesMade == 11)
        #expect(progress.mixesToMake == 20)
        #expect(progress.counted == "Song 2 of 2 · 11 of 20 mixes")
    }

    /// A song's last count can come in after the next song began: it is
    /// the song before's, so the bar never jumps ahead and back.
    @Test func aCountOfTheSongBeforeIsIgnored() throws {
        // Arrange
        var run = Self.choosing()
        try run.start(songs: ["Harbor Road", "Night Drive"], mixes: 20)
        run.reach("Night Drive", number: 2, madeBefore: 8)
        let reached = run

        // Act
        run.count(made: 8, of: 8, onSong: 1)

        // Assert
        #expect(run == reached)
    }

    /// Songs that make more than was counted, as when a song's mixes were
    /// deleted after the count, stretch the bar rather than overfill it.
    @Test func mixesPastTheCountStretchIt() throws {
        // Arrange
        var run = Self.choosing()
        try run.start(songs: ["Harbor Road"], mixes: 4)

        // Act
        run.count(made: 6, of: 8, onSong: 1)

        // Assert
        guard case .exporting(let progress) = run.mode else {
            Issue.record("Not exporting: \(run.mode)")
            return
        }
        #expect(progress.mixesToMake == 8)
        #expect(progress.counted == "6 of 8 mixes")
    }

    /// A song that ends short of its count, failed partway, takes the
    /// rest off the whole export's count: the bar never goes back, and
    /// still ends full.
    @Test func aSongEndingShortOfItsCountTakesTheRestOffTheWhole() throws {
        // Arrange: 8 and 2 mixes counted; the first song failed after 3
        var run = Self.choosing()
        try run.start(songs: ["Harbor Road", "Night Drive"], mixes: 10)
        run.count(made: 3, of: 8, onSong: 1)

        // Act
        run.settle(song: 1, made: 3, counted: 8)
        run.reach("Night Drive", number: 2, madeBefore: 3)
        run.count(made: 2, of: 2, onSong: 2)

        // Assert
        guard case .exporting(let progress) = run.mode else {
            Issue.record("Not exporting: \(run.mode)")
            return
        }
        #expect(progress.counted == "Song 2 of 2 · 5 of 5 mixes")
    }

    @Test func progressOffAnExportChangesNothing() throws {
        // Arrange
        let runs = [Self.choosing(), try Self.finished()]

        // Act
        let moved = runs.map { run in
            var moved = run
            moved.reach("Night Drive", number: 2, madeBefore: 8)
            moved.count(made: 3, of: 12, onSong: 2)
            return moved
        }

        // Assert
        #expect(moved == runs)
    }

    @Test func theExportEndsOnWhatItCameTo() throws {
        // Arrange
        var report = ExportReport()
        report.add(filesMade: 8)
        var run = try Self.exporting()

        // Act
        run.end(with: report, mixes: .inFolder(Self.folder))

        // Assert
        #expect(run.mode == .finished(report, mixes: .inFolder(Self.folder)))
        #expect(run.isOpen)
    }

    @Test func cancelClosesTheSheet() throws {
        // Arrange
        var run = Self.choosing()

        // Act
        try run.close()

        // Assert
        #expect(!run.isOpen)
    }

    @Test func doneClosesTheSheetOnWhatItShowed() throws {
        // Arrange
        var run = try Self.finished()

        // Act
        try run.close()

        // Assert: it doesn't change as it slides away
        #expect(!run.isOpen)
        #expect(run.mode == .finished(ExportReport(), mixes: .inFolder(Self.folder)))
    }

    @Test func theSheetDoesntCloseWhileAnExportRunsOrStops() throws {
        // Arrange
        var running = try Self.exporting()
        var stopping = try Self.stopping()

        // Act & Assert
        #expect(throws: ExportRun.Refusal.exporting) { try running.close() }
        #expect(throws: ExportRun.Refusal.exporting) { try stopping.close() }
        #expect(running.isOpen && stopping.isOpen)
    }

    /// Stop ends an export once the mix in hand is made, which takes a
    /// moment: meanwhile the sheet says it is stopping, as import does.
    @Test func stopShowsTheExportStoppingUntilItEnds() throws {
        // Arrange
        var run = try Self.exporting(["Harbor Road", "Night Drive"])
        run.count(made: 3, of: 8, onSong: 1)

        // Act
        try run.stop()

        // Assert
        #expect(
            run.mode
                == .stopping(
                    .init(song: "Harbor Road", songNumber: 1, songCount: 2, done: 3, total: 8)))
    }

    @Test func aStoppingExportGoesOnShowingItsLastMixAndEnds() throws {
        // Arrange
        var report = ExportReport()
        report.add(filesMade: 4)
        report.stop()
        var run = try Self.stopping()

        // Act: the mix in hand made, then the end
        run.count(made: 4, of: 8, onSong: 1)
        let counted = run.mode
        run.reach("Night Drive", number: 2, madeBefore: 4)
        let reached = run.mode
        run.end(with: report, mixes: .inFolder(Self.folder))

        // Assert: still stopping, on the same song, until it ends
        #expect(counted == .stopping(.init(song: "Harbor Road", done: 4, total: 8)))
        #expect(reached == counted)
        #expect(run.mode == .finished(report, mixes: .inFolder(Self.folder)))
    }

    /// Stop is offered only while something runs, so with nothing to
    /// stop it is refused, changing nothing.
    @Test func stopWithNothingToStopIsRefused() throws {
        // Arrange
        let runs = [ExportRun(), Self.choosing(), try Self.stopping(), try Self.finished()]

        // Act
        let stopped = runs.map { run in
            var stopped = run
            #expect(throws: ExportRun.Refusal.nothingToStop) { try stopped.stop() }
            return stopped
        }

        // Assert
        #expect(stopped == runs)
        #expect(runs.allSatisfy { !$0.isStoppable })
        #expect(try Self.exporting().isStoppable)
    }

    /// An export, or a copy of its mixes, running or stopping is working,
    /// as the sheet can't close then, so its sheet refuses Quit too; on
    /// the choices, or once it has ended, nothing is.
    @Test func anExportOrACopyRunningOrStoppingIsWorking() throws {
        // Arrange
        let copy = { (state: MixesCopy.State) in
            ExportRun(openOn: .finished(ExportReport(), mixes: .ofSongs(state)))
        }
        let progress = MixesCopy.Progress(song: "Harbor Road", copied: 1, total: 4)
        let working = [
            try Self.exporting(), try Self.stopping(), copy(.copying(progress)),
            copy(.stopping(progress)),
        ]
        let idle = [ExportRun(), Self.choosing(), try Self.finished(), copy(.notCopied)]

        // Act
        let isWorking = (working + idle).map(\.isWorking)

        // Assert: working where closing is refused
        #expect(isWorking == [true, true, true, true, false, false, false, false])
        for run in working {
            var closed = run
            #expect(throws: ExportRun.Refusal.self) { try closed.close() }
        }
        for run in idle {
            var closed = run
            #expect(throws: Never.self) { try closed.close() }
        }
    }

    /// An export stopping still makes the mix in hand, as one running
    /// does: choosing another library stops one running, and lets one
    /// stopping finish its mix as the window goes.
    @Test func anExportRunningOrStoppingIsMakingMixes() throws {
        // Arrange
        let runs = [
            ExportRun(), Self.choosing(), try Self.exporting(), try Self.stopping(),
            try Self.finished(),
        ]

        // Act
        let making = runs.map(\.makingMixes)

        // Assert
        #expect(making == [nil, nil, .running, .stopping, nil])
    }
}
