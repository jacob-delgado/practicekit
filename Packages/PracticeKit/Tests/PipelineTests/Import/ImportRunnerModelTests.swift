import Foundation
import Library
import Pipeline
import Separation
import Testing

/// The import runner and the separation model: songs wait for it, the
/// download is asked for, and a model that won't load is put aside.
@MainActor
struct ImportRunnerModelTests {
    @Test func withTheModelMissingSongsWaitAndTheDownloadIsAsked() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: SeparatorLoads().load)
        await separation.refresh()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }

        // Act
        runner.add([try workspace.writeSong(named: "Song.wav")])

        // Assert
        #expect(runner.isAskingToDownload)
        #expect(runner.queue.items.map(\.status) == [.waiting])
    }

    @Test func downloadingTheModelImportsTheSongsWaiting() async throws {
        // Arrange: a song waiting for the model
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: SeparatorLoads().load)
        await separation.refresh()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        runner.add([try workspace.writeSong(named: "Song.wav")])

        // Act
        await runner.downloadModel()
        await runner.start()?.value

        // Assert
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [.imported(as: "Song", found: nil)])
    }

    @Test func aModelThatWontLoadIsPutAsideAndTheSongFails() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await separation.download()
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

    @Test func aModelThatWontLoadLeavesTheSongsAfterWaitingAndAsks() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await separation.download()
        let runner = ImportRunner(library: workspace.library, separation: separation) { false }
        let endings = Endings(of: runner)

        // Act
        runner.add([
            try workspace.writeSong(named: "First.wav"),
            try workspace.writeSong(named: "Second.wav"),
        ])
        await runner.start()?.value

        // Assert: the song that met it says why; the next waits for a new one
        #expect(runner.queue.items.map(\.status) == [.failed(.modelUnavailable), .waiting])
        #expect(endings.names == ["First: failed"])
        #expect(runner.isAskingToDownload)
    }
}
