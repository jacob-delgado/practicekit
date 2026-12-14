import Foundation
import Library
import Pipeline
import Separation
import Testing

@MainActor
struct ImportRunnerTests {
    @Test func songsAreImportedOneAtATimeInTheOrderAdded() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let runner = try await Self.runner(in: workspace)
        let endings = Endings(of: runner)
        let first = try workspace.writeSong(named: "First.wav")
        let second = try workspace.writeSong(named: "Second.wav")

        // Act
        runner.add([first, second])
        await runner.start()?.value

        // Assert
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [
                .imported(as: "First", found: nil), .imported(as: "Second", found: nil),
            ])
        #expect(endings.names == ["First: imported", "Second: imported"])
        #expect(try LibraryScanner.songs(in: workspace.library).map(\.name) == ["First", "Second"])
    }

    @Test func whatAnalysisFoundStaysWithTheSongImported() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let runner = try await Self.runner(in: workspace)

        // Act
        runner.add([try workspace.writeSong(named: "Song.wav")])
        await runner.start()?.value

        // Assert
        guard case .imported(_, let found) = runner.queue.items.first?.status else {
            Issue.record("Not imported")
            return
        }
        #expect(found?.tempoBPM != nil)
    }

    @Test func aStoppedSongLeavesTheLibraryAsItWas() async throws {
        // Arrange: separating
        let workspace = try Workspace()
        defer { workspace.remove() }
        let held = HeldSeparator()
        let runner = try await Self.runner(in: workspace, separator: held)
        let endings = Endings(of: runner)
        runner.add([try workspace.writeSong(named: "Song.wav")])
        let run = runner.start()
        await held.untilStarted()
        let song = try #require(runner.queue.items.first)

        // Act
        runner.stop(song.id)
        await run?.value

        // Assert
        #expect(runner.queue.items.map(\.status) == [.stopped])
        #expect(endings.names == ["Song: stopped"])
        #expect(try LibraryScanner.songs(in: workspace.library).isEmpty)
    }

    @Test func aStopAfterTheSongIsInTheLibraryLeavesItImported() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let runner = try await Self.runner(in: workspace)
        runner.add([try workspace.writeSong(named: "Song.wav")])
        await runner.start()?.value
        let song = try #require(runner.queue.items.first)

        // Act: Stop, as last drawn
        runner.stop(song.id)

        // Assert
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [.imported(as: "Song", found: nil)])
    }

    @Test func aSongWaitingItsTurnCanBeLeftOut() async throws {
        // Arrange: the first song separating, the second waiting
        let workspace = try Workspace()
        defer { workspace.remove() }
        let held = HeldSeparator()
        let runner = try await Self.runner(in: workspace, separator: held)
        runner.add([
            try workspace.writeSong(named: "First.wav"),
            try workspace.writeSong(named: "Second.wav"),
        ])
        let run = runner.start()
        await held.untilStarted()
        let second = try #require(runner.queue.items.last)

        // Act
        runner.remove(second.id)
        held.letGo()
        await run?.value

        // Assert
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [.imported(as: "First", found: nil)])
        #expect(try LibraryScanner.songs(in: workspace.library).map(\.name) == ["First"])
    }

    @Test func theSongImportingStaysOnTheList() async throws {
        // Arrange: separating
        let workspace = try Workspace()
        defer { workspace.remove() }
        let held = HeldSeparator()
        let runner = try await Self.runner(in: workspace, separator: held)
        runner.add([try workspace.writeSong(named: "Song.wav")])
        let run = runner.start()
        await held.untilStarted()
        let song = try #require(runner.queue.items.first)

        // Act
        runner.remove(song.id)
        held.letGo()
        await run?.value

        // Assert
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [.imported(as: "Song", found: nil)])
    }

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

    @Test func aSongInTheLibraryIsSeparatedAgainOnlyWhenAsked() async throws {
        // Arrange: the song imported once, then added again
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try workspace.writeSong(named: "Song.wav")
        let first = try await Self.runner(in: workspace)
        first.add([file])
        await first.start()?.value
        let runner = try await Self.runner(in: workspace)
        runner.add([file])
        let added = runner.queue.items.map(\.status)
        let song = try #require(runner.queue.items.first)

        // Act
        runner.importAgain(song.id)
        await runner.start()?.value

        // Assert
        #expect(added == [.alreadyInLibrary(as: "Song")])
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [.imported(as: "Song", found: nil)])
    }

    @Test func clearingFinishedTakesEverySongFinishedWithOff() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let runner = try await Self.runner(in: workspace)
        runner.add([
            try workspace.writeSong(named: "First.wav"),
            try workspace.writeSong(named: "Second.wav"),
        ])
        await runner.start()?.value

        // Act
        runner.clearFinished()

        // Assert
        #expect(runner.queue.items.isEmpty)
        #expect(!runner.isBusy)
    }

    /// A runner importing into `workspace`'s library, the model ready,
    /// separating with `separator`.
    private static func runner(
        in workspace: Workspace, separator: some StemSeparating = FakeSeparator()
    ) async throws -> ImportRunner {
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset
        ) { _ in separator }
        await separation.download()
        try #require(separation.isReady)
        return ImportRunner(library: workspace.library, separation: separation) { false }
    }
}

/// How each song's import ended, as a runner told it, by its file's name.
@MainActor
final class Endings {
    private(set) var names: [String] = []

    init(of runner: ImportRunner) {
        runner.onEnded = { [weak self] item, ending in
            let name = item.file.deletingPathExtension().lastPathComponent
            switch ending {
            case .imported: self?.names.append("\(name): imported")
            case .stopped: self?.names.append("\(name): stopped")
            case .failed: self?.names.append("\(name): failed")
            }
        }
    }
}

extension ImportQueue.Status {
    /// The status with what analysis found left out, which a synthesized
    /// song's tone makes hard to foresee.
    fileprivate var foundLeftOut: ImportQueue.Status {
        guard case .imported(let song, _) = self else { return self }
        return .imported(as: song, found: nil)
    }
}
