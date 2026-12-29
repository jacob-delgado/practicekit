import Foundation
import Library
import Observation
import PracticeVocabulary

/// How a song's import ended, as ``ImportRunner`` tells its window.
public enum ImportEnding: Equatable, Sendable {
    /// In the library, as this song.
    case imported(SavedSong)
    /// In the library, as this song, its new tracks in, but `unsaved` not
    /// saved with them.
    case partlyImported(SavedSong, without: SongImporter.Unsaved)
    /// Stopped by the person before it finished.
    case stopped
    /// Could not be imported, for this reason.
    case failed(ImportFailure)
}

/// What a notification says as a song's import ends, for a person who
/// asked to be told when each song is ready.
public struct ImportNotice: Equatable, Sendable {
    /// Its title.
    public let title: String
    /// Its sentence.
    public let body: String

    /// A notification titled `title`, saying `body`.
    package init(title: String, body: String) {
        self.title = title
        self.body = body
    }
}

extension ImportEnding {
    /// The notification that the import ended so, its title fixed and in
    /// title case, as the HIG asks of one, the song named in its sentence,
    /// where a long title can't push the words out of sight: a song in
    /// the library's songs is ready to practice; one whose tracks are in,
    /// but which the journal couldn't mark ready, isn't listed until Try
    /// Again opens the practice history, so it is said not added yet.
    /// None for an import stopped, which the person did, or failed, which
    /// its row says.
    public var notice: ImportNotice? {
        switch self {
        case .imported(let song), .partlyImported(let song, without: .artwork):
            ImportNotice(title: "Ready to Practice", body: "\(song.title) is in your library.")
        case .partlyImported(let song, without: .details):
            ImportNotice(
                title: "Not Added to Your Songs Yet",
                body: "\(song.title) was separated, but it can't be added to your songs until "
                    + "your practice history can be saved. Open PracticeKit and click Try Again.")
        case .stopped, .failed: nil
        }
    }
}

/// One window's import queue: adds dropped or chosen songs and imports
/// them one at a time with the app's one separation model, keeping the Mac
/// awake while it does, and telling the window how each ended. Each song
/// moves through ``ImportQueue``'s modes, and only by its transitions.
@MainActor
@Observable
public final class ImportRunner {
    /// The songs, and what has happened to each.
    public private(set) var queue = ImportQueue()
    /// Whether to ask the person to download the separation model: songs
    /// wait for it.
    public var isAskingToDownload = false
    /// The separation model the songs are separated with.
    public let separation: SeparationModel
    /// Told how each song's import ended, as it ends, with the song as
    /// the queue left it.
    @ObservationIgnored
    public var onEnded: (ImportQueue.Item, ImportEnding) async -> Void = { _, _ in }

    @ObservationIgnored private let importer: SongImporter
    /// Who this window's imports are to the separation model, which
    /// separates one import at a time for the whole app.
    @ObservationIgnored private let importerID: UUID
    @ObservationIgnored private let keepsMacAwake: @MainActor () -> Bool
    /// Where the window's run is.
    enum Run {
        /// None runs: no song waits, or the run ended.
        case idle
        /// Importing the songs waiting, one after another, as the model
        /// allows.
        case running(Task<Void, Never>)
        /// The window closed: nothing more is imported.
        case closed

        /// A run began, as `task`, unless the window closed.
        func began(_ task: Task<Void, Never>) -> Run {
            if case .closed = self { self } else { .running(task) }
        }

        /// The run ended: none runs, unless the window closed.
        func ended() -> Run {
            if case .running = self { .idle } else { self }
        }

        /// The window closed.
        func closed() -> Run { .closed }
    }

    private var run = Run.idle
    /// The work importing the song ``ImportQueue`` has importing, which
    /// Stop cancels.
    private var work: Task<SavedSong, any Error>?

    /// Imports into `library`, which the journal knows as `songs`, with
    /// `separation`, putting what it would delete but mustn't in the Trash
    /// with `trashItem`
    /// (``SongImporter/systemTrash`` in the app), which `trashHolds` says
    /// an item is in, and keeping the Mac awake while it does when
    /// `keepsMacAwake` says so.
    public init(
        library: LibraryLocation, songs: any ImportedSongs, separation: SeparationModel,
        trashItem: @escaping @Sendable (URL) throws -> URL,
        trashHolds: @escaping @Sendable (URL) -> Bool = SongImporter.trashHolds,
        trashFolder: @escaping @Sendable (URL) -> URL? = SongImporter.trashFolder,
        keepsMacAwake: @escaping @MainActor () -> Bool
    ) {
        self.separation = separation
        self.keepsMacAwake = keepsMacAwake
        let importerID = UUID()
        self.importerID = importerID
        importer = SongImporter(
            library: library, songs: songs,
            separator: LoadOnFirstUseSeparator(model: separation, importer: importerID),
            trashItem: trashItem, trashHolds: trashHolds, trashFolder: trashFolder)
    }

    /// A runner showing `queue` as it is, which imports nothing: a
    /// preview's.
    public static func showing(
        _ queue: ImportQueue, library: LibraryLocation, separation: SeparationModel
    ) -> ImportRunner {
        let runner = ImportRunner(
            library: library, songs: NoSongs(), separation: separation,
            trashItem: SongImporter.systemTrash
        ) { false }
        runner.queue = queue
        return runner
    }

    /// Whether any song is waiting or importing.
    public var isBusy: Bool { queue.isBusy }

    /// Whether the song importing waits for another window's import to
    /// finish separating: one separates at a time.
    public var waitsForAnotherImport: Bool { separation.isWaiting(importerID) }

    /// Queues `files` and starts importing. Files that are not audio are
    /// listed as failed so the person sees why nothing happened.
    public func add(_ files: [URL]) {
        let before = Set(queue.items.map(\.id))
        queue.add(
            files, songInLibrary: { importer.songInLibrary(from: $0) },
            estimate: SongImporter.estimatedStemBytes(for:))
        for item in queue.items where !before.contains(item.id) && SongImporter.canImport(item.file)
        {
            let id = item.id
            Task {
                let found = await SourceQuality.concerns(about: item.file)
                if !found.isEmpty { queue.noteConcerns(found, for: id) }
            }
        }
        start()
    }

    /// Imports whatever is waiting, once the model is ready: found on
    /// disk, or downloaded, here or in another window. Asks to download it
    /// when it is missing. Returns the run, for a caller that waits for it
    /// to end, which songs waiting for the model keep going; nil while
    /// none runs.
    @discardableResult
    public func start() -> Task<Void, Never>? {
        switch run {
        case .running(let task): return task
        case .closed: return nil
        case .idle:
            guard queue.next != nil else { return nil }
            let task = Task { await importUntilNoneWaits() }
            run = run.began(task)
            return task
        }
    }

    /// Clears away, off the main actor, what imports left in the library
    /// (``SongImporter/sweepEarlierLaunches(at:)``), and returns what it
    /// did, for the person to be told.
    public func sweepEarlierLaunches() async -> SweptTracks {
        await Self.sweepEarlierLaunches(of: importer)
    }

    @concurrent
    private static func sweepEarlierLaunches(of importer: SongImporter) async -> SweptTracks {
        await importer.sweepEarlierLaunches()
    }

    /// Whether the window's run ended as the window closed: its songs
    /// left waiting never import.
    public var isClosed: Bool {
        if case .closed = run { true } else { false }
    }

    /// Ends the window's run, as the window closes: the songs waiting stay
    /// unimported, and the song importing stops as Stop stops it, unless
    /// it is being saved, which finishes. Nothing is imported after.
    public func close() {
        if let importing = queue.items.first(where: { $0.status.progress != nil }) {
            stop(importing.id)
        }
        if case .running(let task) = run { task.cancel() }
        run = run.closed()
    }

    /// Downloads the separation model, for the songs waiting for it.
    public func downloadModel() async {
        await separation.download()
    }

    /// Stops the song `id` if it is importing now. Its import is cancelled,
    /// leaving the library as it was; one that finishes meanwhile stays
    /// finished. A song past importing, as its row's Stop is pressed,
    /// changes nothing.
    public func stop(_ id: ImportQueue.Item.ID) {
        do {
            try queue.askToStop(id)
        } catch {
            // The song moved on as Stop was pressed: nothing to stop.
            return
        }
        work?.cancel()
    }

    /// Takes the song `id` off the list: a finished one, or one waiting
    /// that the person doesn't want imported. A song in the library stays.
    /// One the run began as Don't Import was pressed is stopped: both say
    /// "not this song".
    public func remove(_ id: ImportQueue.Item.ID) {
        do {
            try queue.leaveOut(id)
        } catch .importing {
            stop(id)
        } catch {
            // Gone as the button was pressed: nothing to take off.
        }
    }

    /// What Import Again came to.
    public enum AgainAnswer: Equatable, Sendable {
        /// The song is back in line.
        case queued
        /// The library has come to have the song since it was listed:
        /// its row now offers Separate Again, which asks first.
        case asksFirst
        /// Nothing: the song moved on as the button was pressed.
        case nothing
    }

    /// Puts the song `id` back in line, where importing it again can help,
    /// unless the library has come to have it since it was listed,
    /// imported by another row or window: then importing it again would
    /// replace that song's tracks, which is asked first.
    @discardableResult
    public func importAgain(_ id: ImportQueue.Item.ID) -> AgainAnswer {
        if let item = queue.items.first(where: { $0.id == id }), item.songInLibrary == nil,
            item.status.canImportAgain, let song = importer.songInLibrary(from: item.file)
        {
            queue.noteInLibrary(song, for: id)
            return .asksFirst
        }
        do {
            try queue.importAgain(id)
        } catch {
            // Its button shows only where it can help; gone as it was
            // pressed, there's nothing to import.
            return .nothing
        }
        start()
        return .queued
    }

    /// Makes the tracks of the song `id`, imported here, again from its
    /// file, as Separate Again does where a track it saved can't be read
    /// (``ImportQueue/separateAgain(_:)``). Refused for any other.
    public func separateAgain(_ id: ImportQueue.Item.ID) throws(ImportQueue.Refusal) {
        try queue.separateAgain(id)
        start()
    }

    /// Takes every song finished with off the list.
    public func clearFinished() {
        queue.clearFinished()
    }

    /// The run: imports the songs waiting as the model allows, until none
    /// waits or the window closes.
    private func importUntilNoneWaits() async {
        while queue.next != nil, !Task.isCancelled {
            guard await untilModelReady() else { break }
            await importWaiting()
        }
        run = run.ended()
    }

    /// Returns true once the model is ready; false once the window closes.
    /// Songs come to wait for a model missing, or whose download failed,
    /// are asked once to download it; after a download, its own box says
    /// what to do. The question goes as the model comes, downloaded from
    /// here or another window.
    private func untilModelReady() async -> Bool {
        var mayAsk = true
        for await state in Observations({ [separation] in separation.state }) {
            switch state {
            case .ready:
                isAskingToDownload = false
                return true
            case .missing, .downloadFailed:
                if mayAsk, queue.next != nil { isAskingToDownload = true }
                mayAsk = false
            case .downloading:
                isAskingToDownload = false
                mayAsk = false
            case .paused:
                // Paused by the person, whose window offers Resume.
                mayAsk = false
            case .checking, .verifying, .wontStart, .noFolder: break
            }
        }
        return false
    }

    /// Imports the songs waiting, one after another, while the model stays
    /// ready, keeping the Mac awake meanwhile where the person allows.
    private func importWaiting() async {
        let activity =
            keepsMacAwake()
            ? ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleSystemSleepDisabled], reason: "Importing songs")
            : nil
        defer { if let activity { ProcessInfo.processInfo.endActivity(activity) } }
        // A model deleted as damaged, or one that won't start, leaves
        // the songs after waiting for it, not each failing on it in turn.
        while separation.isReady, !Task.isCancelled,
            let item = queue.beginNext(songInLibrary: importer.songInLibrary(from:))
        {
            await importSong(item)
        }
    }

    private func importSong(_ item: ImportQueue.Item) async {
        let id = item.id
        let work = Task { [importer] in
            try await importer.importSong(
                from: item.file,
                stage: { stage in
                    Task { @MainActor in self.queue.reach(stage, for: id) }
                },
                found: { info in
                    Task { @MainActor in self.queue.noteFound(info, for: id) }
                },
                stemSaved: { stem in
                    Task { @MainActor in self.queue.noteSaved(stem, for: id) }
                })
        }
        self.work = work
        if let ending = await settle(id, after: work) {
            // As the queue left it: a song gone from the library is
            // imported anew, and the sentence names the row's command.
            await onEnded(queue.items.first { $0.id == id } ?? item, ending)
        }
        self.work = nil
    }

    /// Settles the song `id` as its `work` ended, and returns how; nil
    /// when it is back in line, waiting for the model.
    private func settle(
        _ id: ImportQueue.Item.ID, after work: Task<SavedSong, any Error>
    ) async
        -> ImportEnding?
    {
        do {
            let song = try await work.value
            queue.noteImported(id, as: song.title)
            return .imported(song)
        } catch is CancellationError {
            queue.noteStopped(id)
            return .stopped
        } catch SongImporter.Failure.tracksInWithout(let unsaved, let song) {
            queue.notePartlyImported(id, as: song.title, without: unsaved)
            return .partlyImported(song, without: unsaved)
        } catch SeparationModel.Failure.notReady {
            queue.noteModelNotReady(id)
            return isStopped(id) ? .stopped : nil
        } catch {
            let failure = ImportFailure(error)
            queue.noteFailed(id, because: failure)
            return isStopped(id) ? .stopped : .failed(failure)
        }
    }

    private func isStopped(_ id: ImportQueue.Item.ID) -> Bool {
        queue.items.contains { $0.id == id && $0.status == .stopped }
    }
}

/// The songs a runner that imports nothing knows, a preview's: none.
private struct NoSongs: ImportedSongs {
    /// What a runner that imports nothing is asked to keep: nothing is.
    struct ImportsNothing: Error {}

    func facts(of songs: Set<SongID>) -> [SongID: SongFacts] { [:] }
    func begin(_ found: FoundSong) throws { throw ImportsNothing() }
    func finish(_ song: SongID) throws { throw ImportsNothing() }
    /// Nothing begun, nothing to forget: its working folders go.
    func abandon(_ song: SongID) {}
    func updateFound(_ found: FoundSong) throws { throw ImportsNothing() }
}

/// Save Artwork Again, from a song's row.
extension ImportRunner {
    /// What Save Artwork Again came to.
    public enum ArtworkAnswer: Equatable, Sendable {
        /// The artwork of `song`, by its title in the library, is saved:
        /// the song is in whole.
        case saved(song: String)
        /// The artwork of `song` still isn't saved, `because`.
        case unsaved(song: String, because: SongImporter.ArtworkFailure)

        /// What VoiceOver says as it ends, the song named first.
        public var announcement: String {
            switch self {
            case .saved(let song): "\(song): its artwork is saved."
            case .unsaved(let song, let failure):
                "\(song): its artwork still wasn't saved. \(failure.whyAndWhatToDo)"
            }
        }
    }

    /// Saves the artwork of the song `id`, whose new tracks are in without
    /// it, from its file, in a moment, without separating it again
    /// (``ImportQueue/saveArtworkAgain(_:)``). The row is saving at once,
    /// as the press returns, so a second press is refused; the task
    /// returns how the save went. Refused where its row doesn't offer it.
    public func saveArtworkAgain(
        _ id: ImportQueue.Item.ID
    ) throws(ImportQueue.Refusal) -> Task<ArtworkAnswer, Never> {
        guard let item = queue.items.first(where: { $0.id == id }) else { throw .noSuchSong }
        let song = try queue.saveArtworkAgain(id)
        let title = item.songInLibrary ?? item.file.deletingPathExtension().lastPathComponent
        return Task {
            do throws(SongImporter.ArtworkFailure) {
                try await importer.saveArtworkAgain(from: item.file, toSong: song)
                queue.noteArtworkSaved(id)
                return .saved(song: title)
            } catch {
                queue.noteArtworkUnsaved(id, because: error)
                return .unsaved(song: title, because: error)
            }
        }
    }
}
