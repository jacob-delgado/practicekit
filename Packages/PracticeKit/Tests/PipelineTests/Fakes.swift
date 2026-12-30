import AVFoundation
import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Synchronization

/// Splits a song into four copies of itself, a quarter as loud unless
/// `scaledBy` says otherwise, counting its calls.
final class FakeSeparator: StemSeparating {
    private let calls = Mutex(0)
    private let failure: (any Error)?
    private let scale: Float

    init(failing failure: (any Error)? = nil, scaledBy scale: Float = 0.25) {
        self.failure = failure
        self.scale = scale
    }

    var callCount: Int { calls.withLock { $0 } }

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        calls.withLock { $0 += 1 }
        if let failure { throw failure }
        progress(0.5)
        progress(1)
        let scaled = audio.channels.map { $0.map { $0 * scale } }
        return Dictionary(
            uniqueKeysWithValues: Stem.allCases.map {
                ($0, AudioSamples(channels: scaled, sampleRate: audio.sampleRate))
            })
    }
}

/// Separates as ``FakeSeparator`` does once let go: until then, the
/// import it serves waits midway, as through a minutes-long separation.
/// Stopped, it ends with `stoppedFailure`, as Core AI may end a run
/// cancelled with an error of its own, or else as let go.
final class HeldSeparator: StemSeparating {
    private let started = AsyncStream<Void>.makeStream()
    private let release = AsyncStream<Void>.makeStream()
    private let stoppedFailure: (any Error & Sendable)?

    init(failingWhenStopped stoppedFailure: (any Error & Sendable)? = nil) {
        self.stoppedFailure = stoppedFailure
    }

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        started.continuation.yield()
        for await _ in release.stream { break }
        if Task.isCancelled, let stoppedFailure { throw stoppedFailure }
        return try await FakeSeparator().separate(audio, progress: progress)
    }

    /// Returns once a separation has begun.
    func untilStarted() async {
        for await _ in started.stream { return }
    }

    /// Lets the separation held finish.
    func letGo() {
        release.continuation.yield()
    }
}

/// Moves files as the file system does, until a move it is told to fail:
/// as when a disk is pulled, or the Mac loses power, partway.
final class FileMoves: Sendable {
    /// Which moves fail, counted from 1.
    enum Failing {
        /// Only this one.
        case only(Int)
        /// This one and every one after: nothing else happens on disk, as
        /// when the Mac stops dead.
        case from(Int)
    }

    private let failing: Failing
    private let count = Mutex(0)
    private let before: @Sendable (Int) async -> Void

    init(failing: Failing, before: @escaping @Sendable (Int) async -> Void = { _ in }) {
        self.failing = failing
        self.before = before
    }

    func move(_ source: URL, to destination: URL) async throws {
        let number = count.withLock {
            $0 += 1
            return $0
        }
        await before(number)
        switch failing {
        case .only(let failed) where number == failed: throw CocoaError(.fileWriteUnknown)
        case .from(let first) where number >= first: throw CocoaError(.fileWriteUnknown)
        case .only, .from: try FileManager.default.moveItem(at: source, to: destination)
        }
    }
}

/// The Trash, as a folder in a test's workspace.
final class FakeTrash: Sendable {
    let folder: URL

    init(in workspace: Workspace) {
        folder = workspace.url.appending(path: "Trash", directoryHint: .isDirectory)
    }

    /// The Trash of the workspace that holds `library`.
    init(beside library: LibraryLocation) {
        folder = library.folder.deletingLastPathComponent().appending(
            path: "Trash", directoryHint: .isDirectory)
    }

    /// The names of what is in it, in order.
    var names: [String] {
        do {
            return try FileManager.default.contentsOfDirectory(
                atPath: folder.path(percentEncoded: false)
            ).sorted()
        } catch {
            // Nothing was ever put in it.
            return []
        }
    }

    /// Whether it holds a file or folder at `path`.
    func holds(_ path: String) -> Bool {
        FileManager.default.fileExists(
            atPath: folder.appending(path: path).path(percentEncoded: false))
    }

    /// Whether `item` is in it, at any depth.
    func holds(item: URL) -> Bool {
        let inside = item.resolvingSymlinksInPath().pathComponents
        let trash = folder.resolvingSymlinksInPath().pathComponents
        return inside.count > trash.count && Array(inside.prefix(trash.count)) == trash
    }

    /// Puts `item` in it, and returns where it went.
    func trash(_ item: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let trashed = folder.appending(path: item.lastPathComponent)
        try FileManager.default.moveItem(at: item, to: trashed)
        return trashed
    }
}

/// A throwaway folder for one test, removed when the test's `defer` runs,
/// and what the journal keeps of the songs imported into its library.
struct Workspace {
    let url: URL
    /// The journal's songs of the library.
    let songs = KeptSongs()

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(
            path: "PipelineTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    var library: LibraryLocation { LibraryLocation(folder: url.appending(path: "Library")) }

    /// The library's songs, as a window lists them: its folders, joined
    /// to what the journal keeps.
    @MainActor
    func listed() throws -> [Song] {
        try LibraryScanner.scan(in: library).songs(knowing: songs.ready)
    }

    /// A runner importing into the library, its songs kept by ``songs``,
    /// with `separation`, never keeping the Mac awake.
    @MainActor
    func runner(on separation: SeparationModel) -> ImportRunner {
        ImportRunner(library: library, songs: songs, separation: separation) { false }
    }

    /// What the journal keeps of `song`, once it is ready.
    @MainActor
    func facts(of song: SavedSong) -> SongFacts? {
        SongID(folderName: song.folder.lastPathComponent).flatMap { songs.ready[$0] }
    }

    /// Its Trash, for an exporter or importer that must never reach the
    /// Mac's.
    var trash: FakeTrash { FakeTrash(in: self) }

    /// The files left in the library's hidden working folder, where imports
    /// assemble their songs: all but the runs' lock files, which this run,
    /// the tests', keeps while it runs.
    var leftovers: [String] {
        let folder = library.folder.appending(path: ".importing").path(percentEncoded: false)
        let paths = FileManager.default.enumerator(atPath: folder)?.allObjects as? [String] ?? []
        return paths.filter { path in
            var isFolder: ObjCBool = false
            FileManager.default.fileExists(atPath: folder + "/" + path, isDirectory: &isFolder)
            return !isFolder.boolValue && !path.hasSuffix("/" + ImportLaunch.lockFileName)
        }
    }

    /// Writes `seconds` of a 220 Hz tone with a click every half second
    /// (120 BPM) as a WAV file named `name`, in the workspace's `folder`.
    func writeSong(
        named name: String, in folder: String = "Downloads", seconds: Double = 2
    ) throws
        -> URL
    {
        let file = url.appending(path: "\(folder)/\(name)")
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let rate = 44_100.0
        let frames = Int(rate * seconds)
        let samples = (0..<frames).map { index -> Float in
            let tone = 0.2 * sin(Float(index) * 2 * .pi * 220 / Float(rate))
            return index % Int(rate / 2) < 200 ? 0.8 : tone
        }
        let format = try requireFormat(rate)
        let output = try AVAudioFile(forWriting: file, settings: format.settings)
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
            let channels = buffer.floatChannelData
        else { throw CocoaError(.fileWriteUnknown) }
        buffer.frameLength = AVAudioFrameCount(frames)
        for channel in 0..<2 {
            for (index, sample) in samples.enumerated() { channels[channel][index] = sample }
        }
        try output.write(from: buffer)
        return file
    }

    /// Writes the tone as an M4A carrying `title`, `artist` and `artwork`,
    /// the way a purchased or ripped song does.
    func writeTaggedSong(
        named name: String, title: String, artist: String, artwork: Data
    ) async throws -> URL {
        let wav = try writeSong(named: "\(UUID().uuidString).wav")
        let file = url.appending(path: "Downloads/\(name)")
        guard
            let session = AVAssetExportSession(
                asset: AVURLAsset(url: wav), presetName: AVAssetExportPresetAppleM4A)
        else { throw CocoaError(.fileWriteUnknown) }
        session.metadata = [
            Self.item(.commonIdentifierTitle, title as NSString),
            Self.item(.commonIdentifierArtist, artist as NSString),
            Self.item(.commonIdentifierArtwork, artwork as NSData),
        ]
        try await session.export(to: file, as: .m4a)
        return file
    }

    /// Writes the tone as the sound of a one-second movie named `name`.
    func writeMovie(named name: String) async throws -> URL {
        let wav = try writeSong(named: "\(UUID().uuidString).wav")
        let file = url.appending(path: "Downloads/\(name)")
        try await TestMovie.make(audioFrom: wav, at: file)
        return file
    }

    private static func item(
        _ identifier: AVMetadataIdentifier, _ value: any NSCopying & NSObjectProtocol
    ) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = value
        return item
    }

    private func requireFormat(_ rate: Double) throws -> AVAudioFormat {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return format
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}

extension Song {
    /// The song `id`, titled `title`, in `folder`, without tracks, its
    /// recording `tuningOffset` semitones off A440 when known: what a test
    /// of exporting's plan needs.
    static func untracked(
        _ id: SongID, in folder: URL, titled title: String, tuningOffset: Double? = nil,
        tuning: SongTuning = SongTuning()
    ) -> Song {
        Song(
            id: id, folder: folder, stems: nil,
            facts: SongFacts(
                title: title, recordingSeconds: 2, recordingTuningSemitones: tuningOffset,
                stemsID: UUID(), tuning: tuning))
    }
}

extension SongImporter {
    /// An importer as the app makes one, but whose Trash is the one of
    /// the test's workspace, beside `library`: a test never reaches the
    /// Mac's unless it asks for it.
    init(
        library: LibraryLocation, songs: any ImportedSongs, separator: any StemSeparating,
        launch: ImportLaunch = .current,
        moveItem: @escaping @Sendable (URL, URL) async throws -> Void = {
            try FileManager.default.moveItem(at: $0, to: $1)
        }
    ) {
        self.init(
            library: library, songs: songs, separator: separator, launch: launch,
            moveItem: moveItem, trashItem: FakeTrash(beside: library).trash,
            trashFolder: { [folder = FakeTrash(beside: library).folder] _ in folder })
    }
}

extension ImportRunner {
    /// A runner as the app makes one, but whose Trash, where it puts
    /// things and the one it knows, is the test's workspace's, beside
    /// `library`.
    convenience init(
        library: LibraryLocation, songs: any ImportedSongs, separation: SeparationModel,
        keepsMacAwake: @escaping @MainActor () -> Bool
    ) {
        let trash = FakeTrash(beside: library)
        self.init(
            library: library, songs: songs, separation: separation, trashItem: trash.trash,
            trashHolds: trash.holds(item:), trashFolder: { [folder = trash.folder] _ in folder },
            keepsMacAwake: keepsMacAwake)
    }
}

/// The journal's songs as `songs` keeps them, telling each time an import
/// lists them once armed: as an import does as it saves, before it waits
/// its turn (`SongSaves`), with no other sign of the wait.
@MainActor
final class ListingsAtSave: ImportedSongs {
    private let songs: any ImportedSongs
    private let listed = AsyncStream<Void>.makeStream()
    private var isArmed = false

    init(_ songs: any ImportedSongs) {
        self.songs = songs
    }

    /// Each listing from now on is told.
    func arm() {
        isArmed = true
    }

    /// Returns once the songs are listed after ``arm()``.
    func untilListed() async {
        for await _ in listed.stream { return }
    }

    func facts(of ids: Set<SongID>) throws -> [SongID: SongFacts] {
        if isArmed { listed.continuation.yield() }
        return try songs.facts(of: ids)
    }

    func begin(_ found: FoundSong) throws { try songs.begin(found) }
    func finish(_ song: SongID) throws { try songs.finish(song) }
    func abandon(_ song: SongID) async throws { try await songs.abandon(song) }
    func updateFound(_ found: FoundSong) throws { try songs.updateFound(found) }
}

/// Separates as `separator` does, then arms `listings`, as the import
/// goes on to save.
struct ArmingAsItEnds<Separator: StemSeparating>: StemSeparating {
    let separator: Separator
    let listings: ListingsAtSave

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        let stems = try await separator.separate(audio, progress: progress)
        await listings.arm()
        return stems
    }
}

/// Something that happens once, which a test double waits for at an
/// `await`, never blocking a thread of Swift's pool: CI's runner has
/// three, so each one held takes a third of the pool from every other
/// test until it lets go (`CLAUDE.md`, *Tests*). Once it has happened,
/// every wait for it ends at once.
final class Event: Sendable {
    private enum State {
        case waiting([UUID: CheckedContinuation<Void, Never>])
        case happened
    }

    private let state = Mutex(State.waiting([:]))

    /// Ends every wait for it, and any begun from now.
    func happen() {
        let waiting = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            guard case .waiting(let waiting) = state else { return [] }
            state = .happened
            return Array(waiting.values)
        }
        for waiter in waiting { waiter.resume() }
    }

    /// Waits for it, `limit` at most, as a slow disk would at worst; says
    /// whether it happened.
    func wait(atMost limit: Duration) async -> Bool {
        await withTaskGroup(of: Bool.self) { race in
            race.addTask {
                await self.wait()
                return !Task.isCancelled
            }
            race.addTask {
                do {
                    try await Task.sleep(for: limit)
                } catch {
                    // It happened first, and this wait was called off.
                }
                return false
            }
            let first = await race.next() ?? false
            race.cancelAll()
            return first
        }
    }

    /// Waits until it happens, however long, as a double held until the
    /// test lets it go does; throws `CancellationError` if the wait is
    /// cancelled, as a sleep does, even when it happened first: the
    /// doubles are cancelled only as the work they hold is called off,
    /// which then ends either way.
    func waitUntilItHappens() async throws {
        await wait()
        try Task.checkCancellation()
    }

    /// Waits until it happens, or the wait is cancelled.
    private func wait() async {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiter in
                let isOver = state.withLock { state -> Bool in
                    // Called off before it could be called off: over too.
                    guard case .waiting(var waiting) = state, !Task.isCancelled else {
                        return true
                    }
                    waiting[id] = waiter
                    state = .waiting(waiting)
                    return false
                }
                if isOver { waiter.resume() }
            }
        } onCancel: {
            let waiter = state.withLock { state -> CheckedContinuation<Void, Never>? in
                guard case .waiting(var waiting) = state else { return nil }
                let waiter = waiting.removeValue(forKey: id)
                state = .waiting(waiting)
                return waiter
            }
            waiter?.resume()
        }
    }
}
