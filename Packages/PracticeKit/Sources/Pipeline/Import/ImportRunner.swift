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
        importer = SongImporter(
            library: library, separator: LoadOnFirstUseSeparator(model: separation))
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

    /// Imports whatever is waiting, asking to download the model first if
    /// it is missing. Returns the run importing, for a caller that waits
    /// for it to end; nil while none runs.
    @discardableResult
    public func start() -> Task<Void, Never>? {
        guard queue.next != nil else { return runner }
        if separation.isReady { run() } else { askForModel() }
        return runner
    }

    /// Asks to download the model, if downloading it is what songs wait
    /// for.
    private func askForModel() {
        switch separation.state {
        case .missing, .failed: isAskingToDownload = true
        case .checking, .downloading, .ready, .noFolder: break
        }
    }

    /// Downloads the separation model, then imports what is waiting.
    public func downloadModel() async {
        await separation.download()
        if separation.isReady { run() }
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

    /// Takes every song finished with off the list.
    public func clearFinished() {
        queue.clearSettled()
    }

    private func run() {
        guard runner == nil else { return }
        runner = Task {
            let activity =
                keepsMacAwake()
                ? ProcessInfo.processInfo.beginActivity(
                    options: [.userInitiated, .idleSystemSleepDisabled], reason: "Importing songs")
                : nil
            // A model put aside as damaged leaves the songs after waiting
            // for one downloaded again, not each failing on it in turn.
            while separation.isReady, let item = queue.beginNext() {
                await importSong(item)
            }
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            runner = nil
            if queue.next != nil { askForModel() }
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

    /// Settles the song `id` as its `work` ended, and returns how: a model
    /// that wouldn't load is put aside to be downloaded again.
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
            if failure == .modelUnavailable { await separation.discardDamagedModel() }
            queue.failed(id, failure)
            return .failed(failure)
        }
    }
}
