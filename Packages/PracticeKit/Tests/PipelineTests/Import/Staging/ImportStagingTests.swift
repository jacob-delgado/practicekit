import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Synchronization
import Testing

/// Tracks made again replace a song's own only once whole and named by
/// the journal: the new are moved in beside the old, which play until the
/// journal names the new, and only then are the old deleted. A failure
/// before leaves the old as they were. The song's mixes, made from the old
/// tracks, never count as made after.
@MainActor
struct ImportStagingTests {
    /// A song imported into `workspace`'s library from `source`, its
    /// tracks marked so the same ones can be told apart: its folder, and
    /// the mark.
    private static func markedSong(
        from source: URL, in workspace: Workspace
    ) async throws -> (song: URL, mark: URL) {
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mark = try #require(SongFolder.stemsFolders(in: song).first).appending(path: "old")
        try Data().write(to: mark)
        return (song, mark)
    }

    @Test func aFailureAsTheNewTracksMoveInLeavesTheOld() async throws {
        // Arrange: a song in the library, its tracks marked
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let (song, mark) = try await Self.markedSong(from: source, in: workspace)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: FileMoves(failing: .only(1)).move)

        // Act: separated again, the new tracks fail to move in
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: the old tracks, as they were, and named; nothing left over
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(SongFolder.stemsFolders(in: song).count == 1)
        #expect(try workspace.listed().first?.isPlayable == true)
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func aJournalThatCantNameTheNewTracksKeepsTheOld() async throws {
        // Arrange: a song in the library, its tracks marked, and a journal
        // that can't keep what is found
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let (song, mark) = try await Self.markedSong(from: source, in: workspace)
        let named = try #require(workspace.songs.ready.first?.value.stemsID)
        workspace.songs.failing = [.updateFound]
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())

        // Act
        await #expect(throws: KeptSongs.Refused.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: the old tracks play on, and the new are gone
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(SongFolder.stemsFolders(in: song).map(\.lastPathComponent) == ["stems-\(named)"])
        #expect(try workspace.listed().first?.isPlayable == true)
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func theOldTracksGoOnceTheJournalNamesTheNew() async throws {
        // Arrange: a song in the library, its tracks marked
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let (song, mark) = try await Self.markedSong(from: source, in: workspace)
        var besideAsNamed: [URL] = []
        workspace.songs.onStep = { step in
            if step == .updateFound { besideAsNamed = SongFolder.stemsFolders(in: song) }
        }

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source)

        // Assert: both sets in the song as the journal named the new; then
        // the new alone
        let named = try #require(workspace.songs.ready.first?.value.stemsID)
        #expect(besideAsNamed.count == 2)
        #expect(SongFolder.stemsFolders(in: song).map(\.lastPathComponent) == ["stems-\(named)"])
        #expect(!FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(try workspace.listed().first?.isPlayable == true)
    }

    @Test func separatingAgainPutsTheSongsOldMixesInTheTrash() async throws {
        // Arrange: a song with a mix made from its tracks
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mixes = song.appending(path: "mixes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))
        let trash = FakeTrash(in: workspace)

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            trashItem: trash.trash
        ).importSong(from: source)

        // Assert: made from the old tracks, so in the Trash, not kept as made
        #expect(trash.holds("Earlier mixes of Song/Song - no guitar.m4a"))
        #expect(!FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false)))
    }

    /// A song's title, from its file's tags, names what goes to the Trash
    /// as one item there: a slash never makes a folder of it, nor a ".."
    /// takes it out of the Trash.
    @Test(arguments: [
        ("AC/DC", "Earlier mixes of AC-DC"), ("../../x", "Earlier mixes of ..-..-x"),
    ])
    func aTitleNamesOneItemInTheTrash(title: String, named: String) async throws {
        // Arrange: a song with a mix, titled `title` by its tags
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try await workspace.writeTaggedSong(
            named: "Song.m4a", title: title, artist: "The Tide", artwork: Data())
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mixes = SongFolder.mixes(in: song)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))
        let trash = FakeTrash(in: workspace)

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            trashItem: trash.trash
        ).importSong(from: source)

        // Assert: one item in the Trash, its mix inside
        #expect(trash.names == [named])
        #expect(trash.holds("\(named)/Song - no guitar.m4a"))
    }

    @Test func separatingAgainOnADiskWithoutATrashPutsTheOldMixesAside() async throws {
        // Arrange: a song with a mix, on a disk without a Trash
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mixes = SongFolder.mixes(in: song)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            trashItem: { _ in throw CocoaError(.featureUnsupported) }
        ).importSong(from: source)

        // Assert: aside in the song's folder, where Export doesn't count
        // them; nothing deleted
        let aside = song.appending(path: "Earlier mixes/Song - no guitar.m4a")
        #expect(FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false)))
    }

    @Test func aFailureAsTracksAreReplacedPutsTheMixesBack() async throws {
        // Arrange: a song with a mix
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mix = SongFolder.mixes(in: song).appending(path: "Song - no guitar.m4a")
        try FileManager.default.createDirectory(
            at: mix.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: mix)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: FileMoves(failing: .only(2)).move)

        // Act: separated again, the new tracks fail to move in
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: the mixes, as they were, still made from the tracks
        #expect(FileManager.default.fileExists(atPath: mix.path(percentEncoded: false)))
    }

    /// Two windows separating one song again at once replace its tracks
    /// one after the other, as each window imports apart: neither deletes,
    /// as the old, the tracks the other moved in, so the song plays the
    /// tracks the journal names. The first window's replacement is held
    /// open once its tracks are in, as on a slow disk, while the second's
    /// separation ends.
    @Test func twoWindowsSeparatingASongAgainAtOnceLeaveItTracksThatPlay() async throws {
        // Arrange: a song in the library, and two windows to separate it
        // again
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let windows = TwoWindows(song: song)
        workspace.songs.onStep = { step in
            if step == .updateFound { windows.tracksNamed() }
        }
        let first = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: windows.movingTheFirstWindowsTracks)
        let second = SongImporter(
            library: workspace.library, songs: workspace.songs,
            separator: windows.separatingOnceTheFirstsTracksAreIn)

        // Act
        async let firstSaved = first.importSong(from: source)
        async let secondSaved = second.importSong(from: source)
        _ = try await (firstSaved, secondSaved)

        // Assert: the tracks the journal names, alone in the song
        let named = try #require(workspace.songs.ready.first?.value.stemsID)
        #expect(SongFolder.stemsFolders(in: song).map(\.lastPathComponent) == ["stems-\(named)"])
        #expect(try workspace.listed().first?.isPlayable == true)
    }

    /// Stop pressed while an import waits for another window to finish
    /// replacing the same song's tracks stops it then, not once the
    /// other is done, which on a slow disk may be long: nothing of the
    /// song has changed yet, and it hasn't said it is saving, which Stop
    /// can't stop. The other's replacement goes on.
    @Test func stoppingAnImportWaitingItsTurnToReplaceASongStopsItThen() async throws {
        // Arrange: the first window's replacement held open once its
        // tracks are in, and a second window's separation of the song
        // again ended, its import about to wait its turn
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let windows = TwoWindows(song: song, holdingAtMost: .seconds(20))
        let first = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: windows.movingTheFirstWindowsTracks)
        let listings = ListingsAtSave(workspace.songs)
        let second = SongImporter(
            library: workspace.library, songs: listings,
            separator: ArmingAsItEnds(
                separator: windows.separatingOnceTheFirstsTracksAreIn, listings: listings))
        let stages = Mutex<[ImportStage]>([])
        async let firstSaved = first.importSong(from: source)
        let waiting = Task {
            try await second.importSong(from: source) { stage in
                stages.withLock { $0.append(stage) }
            }
        }
        await listings.untilListed()

        // Act
        waiting.cancel()
        let stopped = await waiting.result

        // Assert: stopped while the first's held, never said saving, and
        // the first then goes on
        #expect(!windows.letTheFirstGoOn())
        #expect(throws: CancellationError.self) { try stopped.get() }
        #expect(!stages.withLock { $0 }.contains(.saving))
        _ = try await firstSaved
        let named = try #require(workspace.songs.ready.first?.value.stemsID)
        #expect(SongFolder.stemsFolders(in: song).map(\.lastPathComponent) == ["stems-\(named)"])
    }

    /// An import whose new tracks failed to move in puts the song's mixes
    /// back and settles its working folder before the next window takes
    /// its turn at the song: never after, when its note of the mixes it
    /// put aside would lead it to the next's, and put them back as made.
    @Test func aFailedReplacementIsSettledBeforeTheNextReplacesTheSong() async throws {
        // Arrange: a song with a mix, a first window whose new tracks fail
        // to move in, and a second waiting its turn
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mixes = SongFolder.mixes(in: song)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))
        let windows = AFailedMoveThenAnother(song: song)
        workspace.songs.onStep = { step in
            if step == .abandon { windows.forgetting() }
        }
        let trash = FakeTrash(in: workspace)
        let first = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: windows.movingAllButTheFirstsTracks)
        let second = SongImporter(
            library: workspace.library, songs: workspace.songs,
            separator: windows.separatingOnceTheFirstHasItsTurn,
            moveItem: windows.movingTheSecondsMixesAside, trashItem: trash.trash)

        // Act
        let failed = Task { try await first.importSong(from: source) }
        let replaced = Task {
            try await second.importSong(from: source, stemSaved: windows.secondWrote)
        }
        _ = await failed.result
        windows.firstHasEnded()
        _ = try await replaced.value

        // Assert: made from the old tracks, so in the Trash, not kept as made
        #expect(trash.holds("Earlier mixes of Song/Song - no guitar.m4a"))
        #expect(!FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false)))
    }
}

/// Two windows separating the song in `song` again at once: the first
/// window's new tracks, once moved into the song, wait there until the
/// journal names tracks, as the second window's would be, or a while, as
/// on a slow disk; the second's separation ends once the first's tracks
/// are in.
private final class TwoWindows: Sendable {
    private let song: URL
    private let longest: DispatchTimeInterval
    private let firstsTracksIn = AsyncStream<Void>.makeStream()
    private let named = DispatchSemaphore(value: 0)
    private let firstWentOn = Atomic<Bool>(false)

    /// The windows separating `song` again, the first's tracks held in
    /// it `longest` at most.
    init(song: URL, holdingAtMost longest: DispatchTimeInterval = .seconds(2)) {
        self.song = song
        self.longest = longest
    }

    /// Moves as the file system does; the first window's new tracks, once
    /// in the song, wait for tracks to be named, `longest` at most.
    func movingTheFirstWindowsTracks(_ source: URL, to destination: URL) throws {
        try FileManager.default.moveItem(at: source, to: destination)
        let folder = destination.deletingLastPathComponent().standardizedFileURL
        guard folder == song.standardizedFileURL else { return }
        firstsTracksIn.continuation.yield()
        _ = named.wait(timeout: .now() + longest)
        firstWentOn.store(true, ordering: .sequentiallyConsistent)
    }

    /// The journal named a song's new tracks.
    func tracksNamed() {
        named.signal()
    }

    /// Lets the first window's held tracks go on, and returns whether
    /// they had already, as no longer held.
    func letTheFirstGoOn() -> Bool {
        let wentOn = firstWentOn.load(ordering: .sequentiallyConsistent)
        named.signal()
        return wentOn
    }

    /// Separates as ``FakeSeparator`` does, once the first window's tracks
    /// are in the song.
    var separatingOnceTheFirstsTracksAreIn: some StemSeparating {
        SeparatesAfter(firstsTracksIn.stream)
    }
}

/// Two windows separating the song in `song` again, one after the other:
/// the first's new tracks fail to move in once the second's are written,
/// so it puts the song's mixes back. Its working folder is settled once
/// the second has put the mixes aside again, if it can be, and the
/// second's replacement waits for the first to end.
private final class AFailedMoveThenAnother: Sendable {
    private let song: URL
    private let firstsTurn = AsyncStream<Void>.makeStream()
    private let secondsStemsWritten = DispatchSemaphore(value: 0)
    private let stemsWritten = Atomic<Int>(0)
    private let secondsMixesAside = DispatchSemaphore(value: 0)
    private let firstEnded = DispatchSemaphore(value: 0)
    private let firstSettling = Atomic<Bool>(true)

    init(song: URL) {
        self.song = song
    }

    /// Moves as the file system does, but the first window's new tracks,
    /// once the second's are written, fail to move into the song.
    func movingAllButTheFirstsTracks(_ source: URL, to destination: URL) throws {
        guard
            destination.deletingLastPathComponent().standardizedFileURL
                == song.standardizedFileURL,
            source.lastPathComponent.hasPrefix("stems-")
        else { return try FileManager.default.moveItem(at: source, to: destination) }
        firstsTurn.continuation.yield()
        _ = secondsStemsWritten.wait(timeout: .now() + .seconds(5))
        throw CocoaError(.fileWriteUnknown)
    }

    /// Separates as ``FakeSeparator`` does, once the first window has the
    /// song's turn.
    var separatingOnceTheFirstHasItsTurn: some StemSeparating {
        SeparatesAfter(firstsTurn.stream)
    }

    /// The second window wrote one of its tracks.
    func secondWrote(_ stem: Stem) {
        let written = stemsWritten.add(1, ordering: .sequentiallyConsistent).newValue
        if written == Stem.allCases.count { secondsStemsWritten.signal() }
    }

    /// The first window settles its working folder, the journal first
    /// forgetting the song it began there, which it began as no new
    /// song: as the second puts the mixes aside, or two seconds on.
    func forgetting() {
        guard firstSettling.exchange(false, ordering: .sequentiallyConsistent) else { return }
        _ = secondsMixesAside.wait(timeout: .now() + .seconds(2))
    }

    /// Moves as the file system does; once the second window's moved the
    /// song's mixes aside, it waits for the first to end, five seconds at
    /// most.
    func movingTheSecondsMixesAside(_ source: URL, to destination: URL) throws {
        try FileManager.default.moveItem(at: source, to: destination)
        guard source.standardizedFileURL == SongFolder.mixes(in: song).standardizedFileURL
        else { return }
        secondsMixesAside.signal()
        _ = firstEnded.wait(timeout: .now() + .seconds(5))
    }

    /// The first window's import ended.
    func firstHasEnded() {
        firstEnded.signal()
    }
}

/// Separates as ``FakeSeparator`` does, once `event` comes.
private struct SeparatesAfter: StemSeparating {
    let event: AsyncStream<Void>

    init(_ event: AsyncStream<Void>) {
        self.event = event
    }

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        for await _ in event { break }
        return try await FakeSeparator().separate(audio, progress: progress)
    }
}
