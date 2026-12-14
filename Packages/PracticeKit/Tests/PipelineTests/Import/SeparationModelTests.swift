import Foundation
import Pipeline
import Separation
import Testing

@MainActor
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

    @Test func aCancelledDownloadLeavesItMissing() async throws {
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
        model.cancelDownload()
        await download.value

        // Assert
        #expect(shown == .downloading(0))
        #expect(model.state == .missing)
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
        model.cancelDownload()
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
        model.cancelDownload()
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
        // Arrange: loaded once
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.file)
        let loads = SeparatorLoads()
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset,
            makeSeparator: loads.load)
        await model.download()
        _ = try await model.loadedSeparator()

        // Act: put aside, then downloaded and loaded again
        await model.discardDamagedModel()
        let afterDiscard = model.state
        await model.download()
        _ = try await model.loadedSeparator()

        // Assert
        #expect(afterDiscard == .missing)
        #expect(transport.downloads == 2)
        #expect(loads.loads == 2)
    }
}
