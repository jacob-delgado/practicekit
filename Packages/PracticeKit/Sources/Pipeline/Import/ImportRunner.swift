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
/// awake while it does, and telling the window how each ended.
@MainActor
@Observable
public final class ImportRunner {
    /// The songs, and what has happened to each.
    public private(set) var queue = ImportQueue()
    /// About how many bytes each song's tracks will take.
    public private(set) var estimates: [ImportQueue.Item.ID: Int64] = [:]
    /// Why a queued file may separate less cleanly, if it might.
    public private(set) var concerns: [ImportQueue.Item.ID: [SourceConcern]] = [:]
    /// What analysis found about a song, shown while its instruments separate.
    public private(set) var found: [ImportQueue.Item.ID: SongInfo] = [:]
    /// The stems saved so far, while a song is being saved.
    public private(set) var savedStems: [ImportQueue.Item.ID: [Stem]] = [:]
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
    private var runner: Task<Void, Never>?
    private var current: (id: ImportQueue.Item.ID, work: Task<URL, any Error>)?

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

    /// Whether any song is waiting or importing.
    public var isBusy: Bool { queue.items.contains { !$0.status.isSettled } }

    /// Queues `files` and starts importing. Files that are not audio are
    /// listed as failed so the person sees why nothing happened.
    public func add(_ files: [URL]) {
        let before = Set(queue.items.map(\.id))
        queue.add(files) { importer.songInLibrary(from: $0) }
        for item in queue.items where !before.contains(item.id) && SongImporter.canImport(item.file)
        {
            estimates[item.id] = SongImporter.estimatedStemBytes(for: item.file)
            let id = item.id
            Task {
                let found = await SourceQuality.concerns(about: item.file)
                if !found.isEmpty { concerns[id] = found }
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
        switch separation.state {
        case .ready: run()
        case .missing, .failed: isAskingToDownload = true
        case .checking, .downloading, .noFolder: break
        }
        return runner
    }

    /// Downloads the separation model, then imports what is waiting.
    public func downloadModel() async {
        await separation.download()
        if separation.isReady { run() }
    }

    /// Stops the song `id` if it is importing now. Its import is cancelled,
    /// leaving the library as it was; one that finished meanwhile stays
    /// finished.
    public func stop(_ id: ImportQueue.Item.ID) {
        guard current?.id == id else { return }
        current?.work.cancel()
    }

    /// Takes the song `id` off the list: a finished one, or one waiting
    /// that the person doesn't want imported. A song in the library stays.
    public func remove(_ id: ImportQueue.Item.ID) {
        guard current?.id != id else { return }
        queue.remove(id)
        estimates[id] = nil
        concerns[id] = nil
        found[id] = nil
        savedStems[id] = nil
    }

    /// Puts the song `id` back in line, where importing it again can help.
    public func importAgain(_ id: ImportQueue.Item.ID) {
        queue.importAgain(id)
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
            while let item = queue.next {
                await importSong(item)
            }
            if let activity { ProcessInfo.processInfo.endActivity(activity) }
            runner = nil
        }
    }

    private func importSong(_ item: ImportQueue.Item) async {
        let id = item.id
        savedStems[id] = nil
        queue.update(id, to: .importing(.reading))
        let work = Task { [importer] in
            try await importer.importSong(
                from: item.file,
                stage: { stage in
                    Task { @MainActor in self.show(stage, for: id) }
                },
                found: { info in
                    Task { @MainActor in self.found[id] = info }
                },
                stemSaved: { stem in
                    Task { @MainActor in self.savedStems[id, default: []].append(stem) }
                })
        }
        current = (id, work)
        do {
            let folder = try await work.value
            queue.update(id, to: .imported(as: folder.lastPathComponent))
            await onEnded(item, .imported(folder))
        } catch is CancellationError {
            queue.update(id, to: .stopped)
            await onEnded(item, .stopped)
        } catch {
            let failure = ImportFailure(error)
            if failure == .modelUnavailable { await separation.discardDamagedModel() }
            queue.update(id, to: .failed(failure))
            await onEnded(item, .failed(failure))
        }
        current = nil
    }

    private func show(_ stage: ImportStage, for id: ImportQueue.Item.ID) {
        guard current?.id == id,
            case .importing = queue.items.first(where: { $0.id == id })?.status
        else { return }
        queue.update(id, to: .importing(stage))
    }
}

extension ImportRunner {
    /// A song in a preview's queue: its file, what has happened to it, and
    /// what the screen shows beside it.
    public struct PreviewSong: Sendable {
        /// The song's file.
        public var file: URL
        /// What has happened to it.
        public var status: ImportQueue.Status
        /// About how many bytes its tracks will take.
        public var estimate: Int64?
        /// Why it may separate less cleanly.
        public var concerns: [SourceConcern]
        /// What analysis found.
        public var found: SongInfo?
        /// The stems saved so far.
        public var savedStems: [Stem]

        /// The song from `file`, come as far as `status` says.
        public init(
            file: URL, status: ImportQueue.Status, estimate: Int64? = nil,
            concerns: [SourceConcern] = [], found: SongInfo? = nil, savedStems: [Stem] = []
        ) {
            self.file = file
            self.status = status
            self.estimate = estimate
            self.concerns = concerns
            self.found = found
            self.savedStems = savedStems
        }
    }

    /// The queue as if `songs` had been added and had come as far as each
    /// says, for previews: nothing is read, separated or saved.
    public static func preview(
        _ songs: [PreviewSong], library: LibraryLocation, separation: SeparationModel
    ) -> ImportRunner {
        let runner = ImportRunner(library: library, separation: separation) { false }
        runner.queue.add(songs.map(\.file)) { _ in nil }
        for (item, song) in zip(runner.queue.items, songs) {
            runner.queue.update(item.id, to: song.status)
            runner.estimates[item.id] = song.estimate
            runner.concerns[item.id] = song.concerns.isEmpty ? nil : song.concerns
            runner.found[item.id] = song.found
            runner.savedStems[item.id] = song.savedStems.isEmpty ? nil : song.savedStems
        }
        return runner
    }
}
