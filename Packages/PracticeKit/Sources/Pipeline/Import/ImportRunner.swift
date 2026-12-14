import Foundation
import Library
import Observation

/// How a song's import ended, as ``ImportRunner`` tells its window.
public enum ImportEnding: Equatable, Sendable {
    /// In the library, in this folder.
    case imported(URL)
    /// Stopped by the person before it finished.
    case stopped
    /// Could not be imported, for this reason.
    case failed(ImportFailure)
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
    /// Told how each song's import ended, as it ends.
    @ObservationIgnored
    public var onEnded: (ImportQueue.Item, ImportEnding) async -> Void = { _, _ in }

    @ObservationIgnored private let importer: SongImporter
    /// Who this window's imports are to the separation model, which
    /// separates one import at a time for the whole app.
    @ObservationIgnored private let importerID: UUID
    @ObservationIgnored private let keepsMacAwake: @MainActor () -> Bool
    /// The run importing the songs waiting, one after another, while one
    /// goes.
    private var runner: Task<Void, Never>?
    /// The work importing the song ``ImportQueue`` has importing, which
    /// Stop cancels.
    private var work: Task<URL, any Error>?

    /// Imports into `library` with `separation`, keeping the Mac awake
    /// while it does when `keepsMacAwake` says so.
    public init(
        library: LibraryLocation, separation: SeparationModel,
        keepsMacAwake: @escaping @MainActor () -> Bool
    ) {
        self.separation = separation
        self.keepsMacAwake = keepsMacAwake
        let importerID = UUID()
        self.importerID = importerID
        importer = SongImporter(
            library: library,
            separator: LoadOnFirstUseSeparator(model: separation, importer: importerID))
    }

    /// A runner showing `queue` as it is, which imports nothing: a
    /// preview's.
    public static func showing(
        _ queue: ImportQueue, library: LibraryLocation, separation: SeparationModel
    ) -> ImportRunner {
        let runner = ImportRunner(library: library, separation: separation) { false }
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
        if queue.next != nil { run() }
        return runner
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
    /// The song importing stays, as when the run begins it as its row's
    /// button is pressed.
    public func remove(_ id: ImportQueue.Item.ID) {
        do {
            try queue.leaveOut(id)
        } catch {
            // Begun or gone as the button was pressed: it stays as it is.
        }
    }

    /// Puts the song `id` back in line, where importing it again can help.
    public func importAgain(_ id: ImportQueue.Item.ID) {
        do {
            try queue.importAgain(id)
        } catch {
            // Its button shows only where it can help; gone as it was
            // pressed, there's nothing to import.
            return
        }
        start()
    }

    /// Takes every song finished with off the list, and returns them.
    @discardableResult
    public func clearFinished() -> [ImportQueue.Item.ID] {
        queue.clearFinished()
    }

    private func run() {
        guard runner == nil else { return }
        runner = Task {
            while queue.next != nil {
                guard await untilModelReady() else { break }
                await importWaiting()
            }
            runner = nil
        }
    }

    /// Returns true once the model is ready; false if no longer followed.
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
            case .checking, .noFolder: break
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
        // A model put aside as damaged leaves the songs after waiting for
        // one downloaded again, not each failing on it in turn.
        while separation.isReady, let item = queue.beginNext() {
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
        let ending = await settle(id, after: work)
        await onEnded(item, ending)
        self.work = nil
    }

    /// Settles the song `id` as its `work` ended, and returns how.
    private func settle(
        _ id: ImportQueue.Item.ID, after work: Task<URL, any Error>
    ) async
        -> ImportEnding
    {
        do {
            let folder = try await work.value
            queue.finished(id, as: folder.lastPathComponent)
            return .imported(folder)
        } catch is CancellationError {
            queue.stopped(id)
            return .stopped
        } catch {
            let failure = ImportFailure(error)
            queue.failed(id, failure)
            return .failed(failure)
        }
    }
}
