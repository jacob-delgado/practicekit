import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Separation
import Testing

/// The model loaded and run for imports: one separation at a time for
/// the whole app, in turn, the model loaded once, and deleted only as
/// a load fails and its files are found damaged.
///
/// Its tests wait on doubles held open and on observed states (`until`),
/// a wait that never ends if what it waits for never comes: the limit
/// ends it, allowing for the whole target's run, as every test of the
/// target starts at once (`Packages/PracticeKit/CLAUDE.md`, *Tests*).
@MainActor
@Suite(.timeLimit(.minutes(5)))
struct SeparationModelLoadTests {
    /// A tenth of a second of quiet stereo, for a separation.
    private static let audio = AudioSamples(
        channels: Array(repeating: Array(repeating: 0.1, count: 4_410), count: 2),
        sampleRate: 44_100)

    @Test func noSeparatorLoadsUntilTheModelIsReady() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = SeparatorLoads()
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await model.lookOnDisk()

        // Act & Assert
        await #expect(throws: SeparationModel.Failure.notReady) {
            try await Self.separate(with: model)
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
        _ = try await Self.separate(with: model)
        _ = try await Self.separate(with: model)

        // Assert
        #expect(loads.loads == 1)
    }

    @Test func windowsSeparatingAtOnceLoadTheModelOnce() async throws {
        // Arrange: one window's import loading the model
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = HeldSeparatorLoads()
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await model.download()
        let first = Task { try await Self.separate(with: model) }
        await loads.untilStarted()

        // Act: another window's import reaches separating as it loads
        let second = Task { try await Self.separate(with: model) }
        await Task.yield()
        loads.letGo()
        _ = try await (first.value, second.value)

        // Assert
        #expect(loads.loads == 1)
    }

    @Test func anImportWaitingItsTurnSaysSoAndLeavesAtOnceWhenStopped() async throws {
        // Arrange: one window's import loading the model, another's waiting
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = HeldSeparatorLoads()
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await model.download()
        let first = Task { try await Self.separate(with: model) }
        await loads.untilStarted()
        let waiting = UUID()
        let second = Task { try await Self.separate(with: model, for: waiting) }
        await until { model.isWaiting(waiting) }

        // Act: the waiting one stopped
        second.cancel()
        let stopped = await second.result

        // Assert: gone at once, while the first still loads
        #expect(throws: CancellationError.self) { try stopped.get() }
        #expect(!model.isWaiting(waiting))
        loads.letGo()
        _ = try await first.value
    }

    @Test func anImportStoppedAsItLoadsPassesTheTurnToTheNext() async throws {
        // Arrange: one window's import loading the model, another's waiting
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = HeldSeparatorLoads()
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await model.download()
        let ready = model.state
        let first = Task { try await Self.separate(with: model) }
        await loads.untilStarted()
        let waiting = UUID()
        let second = Task { try await Self.separate(with: model, for: waiting) }
        await until { model.isWaiting(waiting) }

        // Act: the first stopped as its load runs
        first.cancel()
        let stopped = await first.result
        loads.letGo()

        // Assert: the next loads the model afresh, which stays ready
        #expect(throws: CancellationError.self) { try stopped.get() }
        await #expect(throws: Never.self) { try await second.value }
        #expect(loads.loads == 2)
        #expect(model.state == ready)
    }

    @Test func aDamagedModelIsDeletedAndDownloadedAgain() async throws {
        // Arrange: deleted as it wouldn't load
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.file)
        let loads = SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable, times: 1)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset,
            makeSeparator: loads.load)
        await model.download()
        try TestModel.damage(in: workspace)
        await #expect(throws: StemSeparator.Failure.modelUnavailable) {
            try await Self.separate(with: model)
        }

        // Act
        await model.download()
        _ = try await Self.separate(with: model)

        // Assert
        #expect(transport.downloads == 2)
        #expect(loads.loads == 2)
    }

    @Test func aDamagedModelThatWontLoadIsDeletedByItself() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await model.download()
        try TestModel.damage(in: workspace)

        // Act
        let failure = await #expect(throws: StemSeparator.Failure.self) {
            try await Self.separate(with: model)
        }

        // Assert
        #expect(failure == .modelUnavailable)
        #expect(model.state == .missing)
    }

    @Test func aModelWhoseFilesCheckOutIsKeptWhenItWontLoad() async throws {
        // Arrange: whole, but it won't load, as when the Mac is short of memory
        let workspace = try Workspace()
        defer { workspace.remove() }
        let transport = ModelTransport(.file)
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: transport), asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await model.download()
        guard case .ready(let folder) = model.state else { throw CancellationError() }

        // Act
        let failure = await #expect(throws: SeparationModel.Failure.self) {
            try await Self.separate(with: model)
        }

        // Assert: not ready, for its box to say why, and kept, not downloaded again
        #expect(failure == .notReady)
        #expect(model.state == .wontStart(folder))
        await model.download()
        #expect(transport.downloads == 1)
    }

    @Test func aSeparatorThatWontStartIsSaidOnceNotForEachSong() async throws {
        // Arrange: whole, but it won't load, with songs in line
        let workspace = try Workspace()
        defer { workspace.remove() }
        var said: [String] = []
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load,
            announce: { said.append($0) })
        await model.download()

        // Act: three songs meet it
        for _ in 1...3 {
            await #expect(throws: SeparationModel.Failure.self) {
                try await Self.separate(with: model)
            }
        }

        // Assert: its box's sentence, once
        #expect(said == [SeparationModel.wontStartSentence])

        // Act: Try Again, and it won't start again
        model.tryAgain()
        await #expect(throws: SeparationModel.Failure.self) { try await Self.separate(with: model) }

        // Assert: said again, as the box comes back
        #expect(said == Array(repeating: SeparationModel.wontStartSentence, count: 2))
    }

    @Test func aModelFoundWholeIsntCheckedAgainThisLaunch() async throws {
        // Arrange: found whole as it wouldn't start, then damaged
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await model.download()
        guard case .ready(let folder) = model.state else { throw CancellationError() }
        await #expect(throws: SeparationModel.Failure.self) { try await Self.separate(with: model) }
        try TestModel.damage(in: workspace)

        // Act: Try Again, and it won't start again
        model.tryAgain()
        let failure = await #expect(throws: SeparationModel.Failure.self) {
            try await Self.separate(with: model)
        }

        // Assert: not checked again, so not found damaged
        #expect(failure == .notReady)
        #expect(model.state == .wontStart(folder))
    }

    @Test func aModelWhoseFilesWentSinceItWasFoundWholeIsDownloadedAgain() async throws {
        // Arrange: found whole as it wouldn't start, then deleted in Finder
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await model.download()
        guard case .ready(let folder) = model.state else { throw CancellationError() }
        await #expect(throws: SeparationModel.Failure.self) { try await Self.separate(with: model) }
        try FileManager.default.removeItem(at: folder)

        // Act: Try Again
        model.tryAgain()
        await #expect(throws: StemSeparator.Failure.self) { try await Self.separate(with: model) }

        // Assert: missing, so its download is offered
        #expect(model.state == .missing)
    }

    @Test func aModelIsntReadyWhileItsFilesAreChecked() async throws {
        // Arrange: whole, but it won't load; its states watched
        let workspace = try Workspace()
        defer { workspace.remove() }
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset,
            makeSeparator: SeparatorLoads(failing: StemSeparator.Failure.modelUnavailable).load)
        await model.download()
        guard case .ready(let folder) = model.state else { throw CancellationError() }
        let states = StatesSeen(of: model)
        await states.untilFirst()

        // Act
        await #expect(throws: SeparationModel.Failure.self) {
            try await Self.separate(with: model)
        }
        await until { states.seen.last == .wontStart(folder) }

        // Assert: checked, not ready, then said not to start
        #expect(states.seen == [.ready(folder), .verifying(folder), .wontStart(folder)])
    }

    @Test func aLoadStoppedLeavesTheModelReady() async throws {
        // Arrange: the model loading for an import
        let workspace = try Workspace()
        defer { workspace.remove() }
        let loads = HeldSeparatorLoads()
        let model = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset, makeSeparator: loads.load)
        await model.download()
        let ready = model.state
        let separation = Task { try await Self.separate(with: model) }
        await loads.untilStarted()

        // Act: Stop pressed
        separation.cancel()
        let stopped = await separation.result

        // Assert
        #expect(throws: CancellationError.self) { try stopped.get() }
        #expect(model.state == ready)
    }

    /// Separates ``audio`` with `model`, for the import `importer`.
    private static func separate(
        with model: SeparationModel, for importer: UUID = UUID()
    ) async throws -> [Stem: AudioSamples] {
        try await model.separate(audio, for: importer) { _ in }
    }
}
