import Foundation
import Pipeline
import Separation
import Testing

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SeparationModelLoadTests {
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
