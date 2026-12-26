import Foundation
import Library
import Pipeline
import Separation
import Synchronization
import Testing

/// A window's import waiting for another window to finish saving the same
/// song can be stopped, as the row's Stop is pressed: it says it is
/// saving, which Stop can't stop, only once its turn comes.
@MainActor
struct WaitingTurnTests {
    @Test func aSongWaitingItsTurnToBeSavedCanBeStopped() async throws {
        // Arrange: another window's new tracks held as they move into the
        // song, as on a slow disk, and this window's separation of it
        // again ended, about to wait its turn
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let other = SlowTracksMoveIn(song: song)
        let otherWindow = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: other.moving)
        async let otherSaved = otherWindow.importSong(from: source)
        await other.untilHeld()
        let listings = ListingsAtSave(workspace.songs)
        let runner = try await Self.runner(
            in: workspace, knowing: listings,
            separator: ArmingAsItEnds(separator: FakeSeparator(), listings: listings))
        let endings = Endings(of: runner)
        runner.add([source])
        let item = try #require(runner.queue.items.first)
        runner.importAgain(item.id)
        let run = runner.start()
        await listings.untilListed()

        // Act
        runner.stop(item.id)
        let wentOn = other.letGo()
        await run?.value

        // Assert: stopped while the other's held, which then goes on
        #expect(!wentOn)
        #expect(runner.queue.items.map(\.status) == [.stopped])
        #expect(endings.names == ["Song: stopped"])
        _ = try await otherSaved
        #expect(try workspace.listed().first?.isPlayable == true)
    }

    /// A runner importing into `workspace`'s library, which the journal
    /// knows as `songs`, the model ready, separating with `separator`.
    private static func runner(
        in workspace: Workspace, knowing songs: any ImportedSongs,
        separator: some StemSeparating
    ) async throws -> ImportRunner {
        let separation = SeparationModel(
            store: TestModel.store(in: workspace, transport: ModelTransport(.file)),
            asset: TestModel.asset
        ) { _ in separator }
        await separation.download()
        try #require(separation.isReady)
        return ImportRunner(library: workspace.library, songs: songs, separation: separation) {
            false
        }
    }
}

/// Another window separating a song again: its new tracks, about to move
/// into the song, wait there until let go, twenty seconds at most, as on a
/// slow disk.
private final class SlowTracksMoveIn: Sendable {
    private let song: URL
    private let held = AsyncStream<Void>.makeStream()
    private let goOn = DispatchSemaphore(value: 0)
    private let wentOn = Atomic<Bool>(false)

    init(song: URL) {
        self.song = song
    }

    /// Moves as the file system does, but tracks into the song once let
    /// go.
    func moving(_ source: URL, to destination: URL) throws {
        let folder = destination.deletingLastPathComponent().standardizedFileURL
        if folder == song.standardizedFileURL, source.lastPathComponent.hasPrefix("stems-") {
            held.continuation.yield()
            _ = goOn.wait(timeout: .now() + .seconds(20))
            wentOn.store(true, ordering: .sequentiallyConsistent)
        }
        try FileManager.default.moveItem(at: source, to: destination)
    }

    /// Returns once the tracks are held, the other window in its turn.
    func untilHeld() async {
        for await _ in held.stream { return }
    }

    /// Lets the tracks held move in, and returns whether they had
    /// already, as no longer held.
    func letGo() -> Bool {
        let had = wentOn.load(ordering: .sequentiallyConsistent)
        goOn.signal()
        return had
    }
}
