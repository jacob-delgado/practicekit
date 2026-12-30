import Foundation
import Pipeline
import Separation
import Testing

/// The separation model as it downloads, and as it is looked for on
/// disk.
///
/// Its tests wait on doubles held open and on observed states (`until`),
/// a wait that never ends if what it waits for never comes: the limit
/// ends it, allowing for the whole target's run, as every test of the
/// target starts at once (`Packages/PracticeKit/CLAUDE.md`, *Tests*).
@MainActor
@Suite(.timeLimit(.minutes(5)))
struct SeparationModelTests {
    @Test func withNoFolderToKeepItInTheModelSaysSo() async {
        // Arrange
        let model = SeparationModel(store: nil, asset: TestModel.asset)

        // Act
        await model.lookOnDisk()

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
        await model.lookOnDisk()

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
        await later.lookOnDisk()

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
        await model.lookOnDisk()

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
        await model.lookOnDisk()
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

    @Test func aDownloadThatNothingComesToSaysItWaitsForTheConnection() async throws {
        // Arrange: downloading, nothing coming
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.holdUntilCancelled)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.lookOnDisk()
        let download = Task { await model.download() }
        await transport.untilStarted()

        // Act: six seconds on
        let estimate = model.downloadEstimate(at: .now + .seconds(6))

        // Assert
        #expect(estimate == .waitingForConnection)
        model.pauseDownload()
        await download.value
    }

    @Test func aDownloadPausedCarriesOnFromWhereItWas() async throws {
        // Arrange: paused once half had come
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.halfThenHold)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.lookOnDisk()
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
        await model.lookOnDisk()
        let download = Task { await model.download() }
        await transport.untilStarted()
        model.pauseDownload()
        await download.value

        // Act
        await model.lookOnDisk()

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
        await model.lookOnDisk()
        let download = Task { await model.download() }
        await transport.untilStarted()

        // Act
        await model.lookOnDisk()

        // Assert
        #expect(model.state == .downloading(0))
        model.pauseDownload()
        await download.value
    }

    @Test func aDownloadBegunWhileTheModelIsLookedForGoesOn() async throws {
        // Arrange: looking on disk, as the app starts
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.holdUntilCancelled)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        let look = Task { await model.lookOnDisk() }

        // Act: Download pressed before the look ends
        let download = Task { await model.download() }
        await transport.untilStarted()
        await look.value

        // Assert
        #expect(model.state == .downloading(0))
        model.pauseDownload()
        await download.value
    }

    @Test func aWindowOpeningAfterADownloadFailedLeavesItSaid() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.failure)),
            asset: TestModel.asset)
        await model.lookOnDisk()
        await model.download()

        // Act
        await model.lookOnDisk()

        // Assert
        #expect(model.state == .downloadFailed)
    }

    @Test func aSecondDownloadWhileOneRunsDownloadsNothingMore() async throws {
        // Arrange: downloading
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.holdUntilCancelled)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset)
        await model.lookOnDisk()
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

    nonisolated private static let folder = URL(filePath: "/Models/test.aimodel")

    /// Songs waiting for the separator import once it is here or on its
    /// way; otherwise they only wait, as Quit says.
    @Test(arguments: [
        (SeparationModel.State.checking, true), (.downloading(0.5), true),
        (.ready(Self.folder), true), (.verifying(Self.folder), true),
        (.missing, false), (.paused(0.5), false), (.wontStart(Self.folder), false),
        (.downloadFailed, false), (.noFolder, false),
    ])
    func theSeparatorComesWhenItIsHereOrOnItsWay(state: SeparationModel.State, comes: Bool) {
        // Act
        let isComing = state.isComing

        // Assert
        #expect(isComing == comes)
    }
}
