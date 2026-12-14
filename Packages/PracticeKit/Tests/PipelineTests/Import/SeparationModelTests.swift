import Foundation
import Pipeline
import Separation
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SeparationModelTests {
    @Test func withNoFolderToKeepItInTheModelSaysSo() async {
        // Arrange
        let model = SeparationModel(store: nil, asset: TestModel.asset)

        // Act
        await model.refresh()

        // Assert
        #expect(model.state == .noFolder)
    }

    @Test func aModelNotDownloadedIsMissing() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset)

        // Act
        await model.refresh()

        // Assert
        #expect(model.state == .missing)
    }

    @Test func aModelDownloadedIsReadyNextTime() async throws {
        // Arrange: downloaded once
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.file)
        let downloaded = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await downloaded.download()
        let later = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)

        // Act
        await later.refresh()

        // Assert
        #expect(downloaded.isReady)
        #expect(later.state == downloaded.state)
        #expect(transport.downloads == 1)
    }

    @Test func aDownloadThatFailsSaysSo() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.failure)),
            asset: TestModel.asset)
        await model.refresh()

        // Act
        await model.download()

        // Assert
        #expect(model.state == .downloadFailed)
    }

    @Test func aDownloadStoppedIsPausedNotMissing() async throws {
        // Arrange: downloading
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.holdUntilCancelled)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.refresh()
        let download = Task { await model.download() }
        await transport.untilStarted()
        let shown = model.state

        // Act
        model.pauseDownload()
        await download.value

        // Assert: what came is kept, to carry on from
        #expect(shown == .downloading(0))
        #expect(model.state == .paused(0))
    }

    @Test func aDownloadPausedCarriesOnFromWhereItWas() async throws {
        // Arrange: paused once half had come
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.halfThenHold)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.refresh()
        let first = Task { await model.download() }
        await transport.untilStarted()
        await until { model.state == .downloading(0.5) }
        model.pauseDownload()
        await first.value
        let paused = model.state

        // Act
        let resumed = Task { await model.download() }
        await transport.untilStarted()

        // Assert
        #expect(paused == .paused(0.5))
        #expect(model.state == .downloading(0.5))
        model.pauseDownload()
        await resumed.value
    }

    @Test func aLookOnDiskLeavesADownloadPaused() async throws {
        // Arrange: paused, as a new window opens
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.holdUntilCancelled)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.refresh()
        let download = Task { await model.download() }
        await transport.untilStarted()
        model.pauseDownload()
        await download.value

        // Act
        await model.refresh()

        // Assert
        #expect(model.state == .paused(0))
    }

    @Test func aLookOnDiskLeavesADownloadGoing() async throws {
        // Arrange: downloading, as a new window opens
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.holdUntilCancelled)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.refresh()
        let download = Task { await model.download() }
        await transport.untilStarted()

        // Act
        await model.refresh()

        // Assert
        #expect(model.state == .downloading(0))
        model.pauseDownload()
        await download.value
    }

    @Test func aSecondDownloadWhileOneRunsDownloadsNothingMore() async throws {
        // Arrange: downloading
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.holdUntilCancelled)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.refresh()
        let download = Task { await model.download() }
        await transport.untilStarted()

        // Act
        await model.download()
        model.pauseDownload()
        await download.value

        // Assert
        #expect(transport.downloads == 1)
    }

    @Test func aDownloadOfAModelHereDownloadsNothing() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.file)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.download()
        let ready = model.state

        // Act
        await model.download()

        // Assert
        #expect(model.state == ready)
        #expect(transport.downloads == 1)
    }

    @Test func aDownloadFailedCanBeTriedAgain() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.failure)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.download()

        // Act
        await model.download()

        // Assert
        #expect(transport.downloads == 2)
    }

    @Test func noSeparatorLoadsUntilTheModelIsReady() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = SeparatorLoads()
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await model.refresh()

        // Act & Assert
        await #expect(throws: StemSeparator.Failure.modelUnavailable) {
            try await model.loadedSeparator()
        }
        #expect(loads.loads == 0)
    }

    @Test func theModelLoadsOnceForEverySong() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = SeparatorLoads()
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await model.download()

        // Act
        _ = try await model.loadedSeparator()
        _ = try await model.loadedSeparator()

        // Assert
        #expect(loads.loads == 1)
    }

    @Test func aDamagedModelIsDeletedAndDownloadedAgain() async throws {
        // Arrange: put aside as it wouldn't load
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.file)
        let loads = SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable, times: 1)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset,
            makeSeparator: loads.load)
        await model.download()
        await #expect(throws: StemSeparator.Failure.modelUnavailable) {
            try await model.loadedSeparator()
        }

        // Act
        await model.download()
        _ = try await model.loadedSeparator()

        // Assert
        #expect(transport.downloads == 2)
        #expect(loads.loads == 2)
    }

    @Test func aModelThatWontLoadIsPutAsideByItself() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await model.download()

        // Act
        let failure = await #expect(throws: StemSeparator.Failure.self) {
            try await model.loadedSeparator()
        }

        // Assert
        #expect(failure == .modelUnavailable)
        #expect(model.state == .missing)
    }

    @Test func aLoadStoppedLeavesTheModelReady() async throws {
        // Arrange: Stop pressed as the model loads
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: SeparatorLoads(failing: CancellationError()).load
        )
        await model.download()
        let ready = model.state

        // Act
        let stopped = await #expect(throws: CancellationError.self) {
            try await model.loadedSeparator()
        }

        // Assert
        #expect(stopped != nil)
        #expect(model.state == ready)
    }
}
