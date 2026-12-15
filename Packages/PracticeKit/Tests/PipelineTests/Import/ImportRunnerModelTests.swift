import Foundation
import Library
import Pipeline
import Separation
import Testing

/// The import runner and the separation model: songs wait for it, the
/// download is asked for, and a model that won't load is deleted if
/// damaged.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ImportRunnerModelTests {
    @Test func withTheModelMissingSongsWaitAndTheDownloadIsAsked() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: SeparatorLoads().load)
        await separation.lookOnDisk()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }

        // Act
        runner.add([try workspace.writeSong(named: "Song.wav")])
        await until { runner.isAskingToDownload }

        // Assert
        #expect(runner.queue.items.map(\.status) == [.waiting])
    }

    @Test func aClosedWindowsSongsWaitingForTheModelAreNotImported() async throws {
        // Arrange: a song waiting for the model, its window closed
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: SeparatorLoads().load)
        await separation.lookOnDisk()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        runner.add([try workspace.writeSong(named: "Song.wav")])
        await until { runner.isAskingToDownload }
        let run = runner.start()
        runner.close()

        // Act: another window downloads the model
        await separation.download()
        await run?.value

        // Assert
        #expect(runner.queue.items.map(\.status) == [.waiting])
        #expect(
            !FileManager.default.fileExists(
                atPath: ImportRunnerTests.song("Song", in: workspace)))
    }

    @Test func downloadingTheModelImportsTheSongsWaiting() async throws {
        // Arrange: a song waiting for the model
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: SeparatorLoads().load)
        await separation.lookOnDisk()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        runner.add([try workspace.writeSong(named: "Song.wav")])

        // Act
        await runner.downloadModel()
        await runner.start()?.value

        // Assert
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [.imported(as: "Song", found: nil)])
    }

    @Test func aDamagedModelIsDeletedAndTheSongFails() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await separation.download()
        try TestModel.damage(in: workspace)
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        let endings = Endings(of: runner)

        // Act
        runner.add([try workspace.writeSong(named: "Song.wav")])
        await runner.start()?.value

        // Assert
        #expect(runner.queue.items.map(\.status) == [.failed(.modelUnavailable)])
        #expect(endings.names == ["Song: failed"])
        #expect(separation.state == .missing)
    }

    @Test func aDamagedModelLeavesTheSongsAfterWaitingAndAsks() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await separation.download()
        try TestModel.damage(in: workspace)
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        let endings = Endings(of: runner)

        // Act
        runner.add([
            try workspace.writeSong(named: "First.wav"),
            try workspace.writeSong(named: "Second.wav"),
        ])
        await until { runner.isAskingToDownload }

        // Assert: the song that met it says why; the next waits for a new one
        #expect(runner.queue.items.map(\.status) == [.failed(.modelUnavailable), .waiting])
        #expect(endings.names == ["First: failed"])
    }

    @Test(arguments: [["Only.wav"], ["First.wav", "Second.wav", "Third.wav"]])
    func aSeparatorThatWontStartKeepsEverySongWaitingUntilItStarts(files: [String]) async throws {
        // Arrange: whole, but it won't start twice, as when the Mac is short of memory
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable, times: 2)
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await separation.download()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        // The model and the rows are read first, as they are what is
        // watched: the count of loads isn't.
        let settled = { (tries: Int) in
            let waiting = runner.queue.items.allSatisfy { $0.status.progress == nil }
            return !separation.isReady && waiting && loads.loads == tries
        }

        // Act
        runner.add(try files.map { try workspace.writeSong(named: $0) })
        await until { settled(1) }

        // Assert: every song waits, the model's box to say why, none failing on it
        #expect(runner.queue.items.map(\.status) == files.map { _ in .waiting })

        // Act: Try Again, the Mac still short of memory
        separation.tryAgain()
        await until { settled(2) }

        // Assert: still waiting, none lost to the try
        #expect(runner.queue.items.map(\.status) == files.map { _ in .waiting })

        // Act: Try Again, and it starts
        separation.tryAgain()
        await until { !runner.isBusy }

        // Assert
        #expect(runner.queue.items.allSatisfy { $0.status.isImported })
        #expect(runner.queue.items.count == files.count)
    }

    @Test func aSongInLineAsAnotherWindowPutsTheModelAsideWaitsForIt() async throws {
        // Arrange: a damaged model loading for one window's song, another's in line
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = HeldSeparatorLoads(failing: StemSeparator.Failure.modelUnavailable)
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await separation.download()
        try TestModel.damage(in: workspace)
        let first = ImportRunner(library: workspace.library, separation: separation) { false }
        let second = ImportRunner(library: workspace.library, separation: separation) { false }
        first.add([try workspace.writeSong(named: "First.wav")])
        await loads.untilStarted()
        second.add([try workspace.writeSong(named: "Second.wav")])
        await until { second.waitsForAnotherImport }

        // Act: the load fails, and the model is deleted
        loads.letGo()
        await until {
            first.queue.items.first?.status.isSettled == true
                && second.queue.items.first?.status.progress == nil
        }

        // Assert: the first says why; the second waits for a new model
        #expect(first.queue.items.map(\.status) == [.failed(.modelUnavailable)])
        #expect(second.queue.items.map(\.status) == [.waiting])
    }

    @Test func aSongAddedWhileTheModelIsLookedForImportsOnceItIsFound() async throws {
        // Arrange: installed, not looked for yet
        let workspace = try Workspace()
        defer { workspace.remove() }
        let store = TestModel.store(in: workspace, transport: ModelTransport(.file))
        await SeparationModel(store: store, asset: TestModel.asset).download()
        let separation = SeparationModel(
            store: store, asset: TestModel.asset, makeSeparator: SeparatorLoads().load)
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        runner.add([try workspace.writeSong(named: "Song.wav")])
        let run = runner.start()

        // Act
        await separation.lookOnDisk()
        await run?.value

        // Assert
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [.imported(as: "Song", found: nil)])
    }

    @Test func aSongAddedWhileTheModelIsLookedForAsksOnceItIsMissing() async throws {
        // Arrange: not installed, not looked for yet
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: SeparatorLoads().load)
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        runner.add([try workspace.writeSong(named: "Song.wav")])

        // Act
        await separation.lookOnDisk()
        await until { runner.isAskingToDownload }

        // Assert
        #expect(runner.queue.items.map(\.status) == [.waiting])
    }

    @Test func songsWaitingStartWhenAnotherWindowDownloadsTheModel() async throws {
        // Arrange: this window's song waiting, the other window's none
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: SeparatorLoads().load)
        await separation.lookOnDisk()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        let other = ImportRunner(library: workspace.library, separation: separation) { false }
        runner.add([try workspace.writeSong(named: "Song.wav")])
        let run = runner.start()

        // Act
        await other.downloadModel()
        await run?.value

        // Assert
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [.imported(as: "Song", found: nil)])
    }

    @Test func aWindowStopsAskingOnceAnotherDownloadsTheModel() async throws {
        // Arrange: both windows' songs waiting, both asking
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.holdUntilCancelled)
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset,
            makeSeparator: SeparatorLoads().load)
        await separation.lookOnDisk()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        let other = ImportRunner(library: workspace.library, separation: separation) { false }
        runner.add([try workspace.writeSong(named: "First.wav")])
        other.add([try workspace.writeSong(named: "Second.wav")])
        await until { runner.isAskingToDownload && other.isAskingToDownload }

        // Act: the other window's Download
        let download = Task { await other.downloadModel() }
        await transport.untilStarted()

        // Assert: this window shows the download instead
        #expect(!runner.isAskingToDownload)
        #expect(separation.state == .downloading(0))
        separation.pauseDownload()
        await download.value
    }

    @Test func twoWindowsSongsSeparateOneAtATime() async throws {
        // Arrange: a song separating in one window
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separator = OverlapCountingSeparator()
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset
        ) { _ in separator }
        await separation.download()
        let first = ImportRunner(library: workspace.library, separation: separation) { false }
        let second = ImportRunner(library: workspace.library, separation: separation) { false }
        first.add([try workspace.writeSong(named: "First.wav")])
        await separator.untilStarted()

        // Act: another window's song reaches separating
        second.add([try workspace.writeSong(named: "Second.wav")])
        await until { second.queue.items.first?.status.progress?.stage == .separating(0) }
        try await Task.sleep(for: .milliseconds(200))
        separator.letGo()
        await first.start()?.value
        await second.start()?.value

        // Assert
        #expect(separator.mostAtOnce == 1)
        #expect(separator.begun == 2)
    }

    @Test func aSongWaitingForAnotherWindowsSeparationSaysSoAndCanStop() async throws {
        // Arrange: a song separating in one window, another's waiting its turn
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separator = OverlapCountingSeparator()
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset
        ) { _ in separator }
        await separation.download()
        let first = ImportRunner(library: workspace.library, separation: separation) { false }
        let second = ImportRunner(library: workspace.library, separation: separation) { false }
        first.add([try workspace.writeSong(named: "First.wav")])
        await separator.untilStarted()
        second.add([try workspace.writeSong(named: "Second.wav")])
        await until { second.waitsForAnotherImport }
        let waiting = try #require(second.queue.items.first)
        try #require(waiting.status.canStop)

        // Act
        second.stop(waiting.id)
        await second.start()?.value

        // Assert: stopped at once, the first still separating
        #expect(second.queue.items.map(\.status) == [.stopped])
        #expect(separator.begun == 1)
        separator.letGo()
        await first.start()?.value
    }
}
