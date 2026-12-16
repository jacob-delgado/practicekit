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

    @Test func aStoppedSongWhoseSeparationEndsInAnErrorIsStopped() async throws {
        // Arrange: separating, by a separator that ends a stopped run in
        // an error of its own
        let workspace = try Workspace()
        defer { workspace.remove() }
        let held = HeldSeparator(failingWhenStopped: StemSeparator.Failure.separationFailed)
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

    @Test(arguments: [SongLeaving.toTheTrash, .deleted])
    func aSongThatLeftAsItWasSeparatedAgainIsToldAsItsRowIsLeft(
        leaving: SongLeaving
    ) async throws {
        // Arrange: a song in the library, separated again
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try workspace.writeSong(named: "Song.wav")
        let first = try await Self.runner(in: workspace)
        first.add([file])
        await first.start()?.value
        let folder = try #require(try LibraryScanner.songs(in: workspace.library).first).folder
        let held = HeldSeparator()
        let runner = try await Self.runner(in: workspace, separator: held)
        let told = ToldItems(of: runner)
        runner.add([file])
        let song = try #require(runner.queue.items.first)
        runner.importAgain(song.id)
        let run = runner.start()
        await held.untilStarted()

        // Act: the song leaves the library as its tracks are made
        try leaving.move(folder, in: workspace)
        held.letGo()
        await run?.value

        // Assert: told of the song as its row is left, offering Import Again
        let row = try #require(runner.queue.items.first)
        #expect(row.status == .failed(leaving.failure))
        #expect(row.again == .importAgain)
        #expect(told.items.map(\.again) == [row.again])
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

    @Test func closingTheWindowStopsTheSongImporting() async throws {
        // Arrange: a song separating
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separator = HeldSeparator()
        let runner = try await Self.runner(in: workspace, separator: separator)
        runner.add([try workspace.writeSong(named: "Song.wav")])
        await separator.untilStarted()
        let run = runner.start()

        // Act
        runner.close()
        separator.letGo()
        await run?.value

        // Assert
        #expect(runner.queue.items.map(\.status) == [.stopped])
        #expect(!FileManager.default.fileExists(atPath: Self.song("Song", in: workspace)))
    }

    /// A run says it is closed, so what counts the songs to import, as
    /// Quit does, passes over its songs left waiting, which never import.
    @Test func aClosedRunSaysSoWithItsSongsLeftWaiting() async throws {
        // Arrange: a song separating, another waiting
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separator = HeldSeparator()
        let runner = try await Self.runner(in: workspace, separator: separator)
        runner.add([
            try workspace.writeSong(named: "Song.wav"), try workspace.writeSong(named: "Next.wav"),
        ])
        let run = runner.start()
        await separator.untilStarted()
        let wasClosed = runner.isClosed

        // Act
        runner.close()
        separator.letGo()
        await run?.value

        // Assert
        #expect(!wasClosed)
        #expect(runner.isClosed)
        #expect(runner.queue.items.map(\.status) == [.stopped, .waiting])
    }

    @Test func dontImportOnASongImportingStopsIt() async throws {
        // Arrange: a song separating, its row's Don't Import pressed as it
        // began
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
        #expect(runner.queue.items.map(\.status) == [.stopped])
        #expect(!FileManager.default.fileExists(atPath: Self.song("Song", in: workspace)))
    }

    @Test func importAgainForASongTheLibraryHasSinceAsksFirst() async throws {
        // Arrange: a song that failed, then imported by another window
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try workspace.writeSong(named: "Song.wav")
        let runner = try await Self.runner(
            in: workspace, separator: FakeSeparator(failing: CocoaError(.fileReadUnknown)))
        runner.add([file])
        await runner.start()?.value
        _ = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: file)
        let song = try #require(runner.queue.items.first)

        // Act
        let answer = runner.importAgain(song.id)

        // Assert: not put in line; its row asks to separate it again
        #expect(answer == .asksFirst)
        #expect(runner.queue.items.map(\.status) == [.failed(.unexpected)])
        #expect(runner.queue.items.first?.again == .separateAgain(song: "Song"))
    }

    @Test func aSongWaitingThatAnotherWindowImportsIsLeftAlone() async throws {
        // Arrange: one window separating a song; another's same song waits
        // behind a song of its own
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separator = OverlapCountingSeparator()
        let first = try await Self.runner(in: workspace, separator: separator)
        let second = ImportRunner(library: workspace.library, separation: first.separation) {
            false
        }
        let song = try workspace.writeSong(named: "Song.wav")
        first.add([song])
        await separator.untilStarted()
        second.add([try workspace.writeSong(named: "Other.wav"), song])

        // Act: the first window's import ends, then the second's own
        separator.letGo()
        await first.start()?.value
        await second.start()?.value

        // Assert: not separated again unasked; its row offers Separate Again
        #expect(
            second.queue.items.map(\.status.foundLeftOut) == [
                .imported(as: "Other", found: nil), .alreadyInLibrary(as: "Song"),
            ])
        #expect(separator.begun == 2)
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

    /// The path of the song `name`'s folder in `workspace`'s library.
    static func song(_ name: String, in workspace: Workspace) -> String {
        workspace.library.folder.appending(path: name).path(percentEncoded: false)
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
            case .partlyImported: self?.names.append("\(name): partly imported")
            case .stopped: self?.names.append("\(name): stopped")
            case .failed: self?.names.append("\(name): failed")
            }
        }
    }
}

extension ImportQueue.Status {
    /// The status with what analysis found left out, which a synthesized
    /// song's tone makes hard to foresee.
    var foundLeftOut: ImportQueue.Status {
        guard case .imported(let song, _) = self else { return self }
        return .imported(as: song, found: nil)
    }
}

/// How a song leaves the library as it is separated again.
enum SongLeaving: CaseIterable, Sendable {
    /// Moved to the Trash.
    case toTheTrash
    /// Deleted.
    case deleted

    /// How the import fails.
    var failure: ImportFailure {
        switch self {
        case .toTheTrash: .songInTheTrash
        case .deleted: .songGone("Song", now: nil)
        }
    }

    /// Moves the song `folder` in `workspace`'s library away so.
    func move(_ folder: URL, in workspace: Workspace) throws {
        switch self {
        case .toTheTrash: _ = try FakeTrash(in: workspace).trash(folder)
        case .deleted: try FileManager.default.removeItem(at: folder)
        }
    }
}

/// The songs a runner told of as their imports ended.
@MainActor
final class ToldItems {
    private(set) var items: [ImportQueue.Item] = []

    init(of runner: ImportRunner) {
        runner.onEnded = { [weak self] item, _ in self?.items.append(item) }
    }
}
