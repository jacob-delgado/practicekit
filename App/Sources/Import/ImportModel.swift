import Foundation
import Library
import Observation
import Pipeline
import Separation

/// The import queue for one window: adds dropped or chosen songs, imports
/// them one at a time, and keeps the Mac awake and the person informed while
/// it does.
@MainActor
@Observable
final class ImportModel {
    enum Setting {
        static let keepAwake = "importKeepsMacAwake"
        static let notify = "importNotifiesWhenReady"
    }

    private(set) var queue = ImportQueue()
    private(set) var estimates: [ImportQueue.Item.ID: Int64] = [:]
    /// Why a queued file may separate less cleanly, if it might.
    private(set) var concerns: [ImportQueue.Item.ID: [SourceConcern]] = [:]
    /// What analysis found about a song, shown while its instruments separate.
    private(set) var found: [ImportQueue.Item.ID: SongInfo] = [:]
    /// The stems saved so far, while a song is being saved.
    private(set) var savedStems: [ImportQueue.Item.ID: [Stem]] = [:]
    /// Each imported song's folder, for hearing its instruments.
    private(set) var imported: [ImportQueue.Item.ID: StemPreviewModel] = [:]
    var isChoosingFiles = false
    var isAskingToDownload = false
    let separation: SeparationModel
    var onImported: () -> Void = {}

    private let library: LibraryLocation
    private let importer: SongImporter
    private let notifier = ReadyNotifier()
    private var runner: Task<Void, Never>?
    private var current: (id: ImportQueue.Item.ID, work: Task<URL, any Error>)?

    init(library: LibraryLocation, separation: SeparationModel) {
        self.library = library
        self.separation = separation
        importer = SongImporter(
            library: library, separator: LoadOnFirstUseSeparator(model: separation))
    }

    /// Whether any song is waiting or importing.
    var isBusy: Bool { queue.items.contains { !$0.status.isSettled } }

    /// Queues `files` and starts importing. Files that are not audio are
    /// listed as failed so the person sees why nothing happened.
    func add(_ files: [URL]) {
        let before = Set(queue.items.map(\.id))
        queue.add(files) { importer.isImported($0) }
        for item in queue.items where !before.contains(item.id) {
            if SongImporter.canImport(item.file) {
                estimates[item.id] = SongImporter.estimatedStemBytes(for: item.file)
                let id = item.id
                Task {
                    let found = await SourceQuality.concerns(about: item.file)
                    if !found.isEmpty { concerns[id] = found }
                }
            } else {
                queue.update(item.id, to: .failed("PracticeKit can't import this kind of file."))
            }
        }
        start()
    }

    /// Imports whatever is waiting, asking to download the model first if
    /// it is missing.
    func start() {
        guard queue.next != nil else { return }
        switch separation.state {
        case .ready: run()
        case .missing, .failed: isAskingToDownload = true
        case .checking, .downloading, .noFolder: break
        }
    }

    func downloadModel() {
        Task {
            await separation.download()
            if separation.isReady { run() }
        }
    }

    /// Stops the song `id`: the one importing now is cancelled; a waiting one
    /// is skipped.
    func stop(_ id: ImportQueue.Item.ID) {
        if current?.id == id {
            current?.work.cancel()
        } else {
            queue.update(id, to: .stopped)
        }
    }

    func remove(_ id: ImportQueue.Item.ID) {
        guard current?.id != id else { return }
        queue.remove(id)
        estimates[id] = nil
        found[id] = nil
        savedStems[id] = nil
        imported[id]?.stop()
        imported[id] = nil
    }

    func importAgain(_ id: ImportQueue.Item.ID) {
        queue.importAgain(id)
        start()
    }

    func clearFinished() {
        queue.clearSettled()
    }

    /// Whether "Tell me when each song is ready" can't work, as
    /// notifications aren't allowed.
    private(set) var notificationsBlocked = false

    func requestNotificationPermission() {
        Task { notificationsBlocked = !(await notifier.requestPermission()) }
    }

    /// Finds out whether notifications are still allowed.
    func checkNotifications() async {
        notificationsBlocked = !(await notifier.isAllowed())
    }

    /// Where songs are saved, the space the waiting songs need, and the
    /// space free.
    var spaceSummary: String {
        let needed = queue.items.filter { !$0.status.isSettled }.compactMap { estimates[$0.id] }
            .reduce(0, +)
        var parts = ["Songs are saved in \(library.folder.path(percentEncoded: false))."]
        if needed > 0 {
            parts.append("These songs need about \(needed.formatted(.byteCount(style: .file))).")
        }
        if let free = freeSpace() {
            parts.append("\(free.formatted(.byteCount(style: .file))) is available.")
        }
        return parts.joined(separator: " ")
    }

    private func freeSpace() -> Int64? {
        var folder = library.folder
        while !FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)),
            folder.pathComponents.count > 1
        {
            folder.deleteLastPathComponent()
        }
        do {
            return try folder.resourceValues(forKeys: [
                .volumeAvailableCapacityForImportantUsageKey
            ]).volumeAvailableCapacityForImportantUsage
        } catch {
            // Unknown, the summary leaves the free space out; a disk that
            // fills says so when the import writes.
            return nil
        }
    }

    private func run() {
        guard runner == nil else { return }
        runner = Task {
            let activity =
                UserDefaults.standard.object(forKey: Setting.keepAwake) as? Bool ?? true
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
            imported[id] = StemPreviewModel(folder: try await work.value)
            queue.update(id, to: .imported)
            onImported()
            if UserDefaults.standard.bool(forKey: Setting.notify) {
                await notifier.announce(item.file.deletingPathExtension().lastPathComponent)
            }
        } catch is CancellationError {
            queue.update(id, to: .stopped)
        } catch StemSeparator.Failure.modelUnavailable {
            await separation.discardDamagedModel()
            queue.update(
                id,
                to: .failed(
                    "The separation model could not be loaded. Import again to download it again."))
        } catch {
            queue.update(id, to: .failed(Self.explain(error)))
        }
        current = nil
    }

    private func show(_ stage: ImportStage, for id: ImportQueue.Item.ID) {
        guard current?.id == id,
            case .importing = queue.items.first(where: { $0.id == id })?.status
        else { return }
        queue.update(id, to: .importing(stage))
    }

    private static func explain(_ error: any Error) -> String {
        switch error {
        case SongImporter.Failure.unreadable:
            "This file isn't audio PracticeKit can read."
        case StemSeparator.Failure.emptyAudio:
            "This file has no sound in it."
        default:
            "Something went wrong while importing. Import it again to retry."
        }
    }
}

extension ImportModel {
    /// A song in a preview's queue: its file's name, what has happened to
    /// it, and what the screen shows beside it.
    struct PreviewSong {
        var file: String
        var status: ImportQueue.Status
        var estimate: Int64?
        var concerns: [SourceConcern] = []
        var found: SongInfo?
        var savedStems: [Stem] = []
    }

    /// The queue as if `songs` had been added and had come as far as each
    /// says, with the separation model in `separation`, for previews. The
    /// library is the sample songs' (``PreviewLibrary/folder``); nothing is
    /// read, separated or saved, and an imported song's instruments are
    /// sample shapes.
    static func preview(
        _ songs: [PreviewSong] = [],
        separation: SeparationModel.State = .ready(PreviewLibrary.folder)
    ) -> ImportModel {
        let model = ImportModel(
            library: LibraryLocation(folder: PreviewLibrary.folder),
            separation: .preview(separation))
        let downloads = URL(filePath: "/Previews/Downloads", directoryHint: .isDirectory)
        model.queue.add(songs.map { downloads.appending(path: $0.file) }) { _ in false }
        for (item, song) in zip(model.queue.items, songs) {
            model.queue.update(item.id, to: song.status)
            model.estimates[item.id] = song.estimate
            model.concerns[item.id] = song.concerns.isEmpty ? nil : song.concerns
            model.found[item.id] = song.found
            model.savedStems[item.id] = song.savedStems.isEmpty ? nil : song.savedStems
            if song.status == .imported {
                model.imported[item.id] = .preview(
                    peaks: Dictionary(
                        uniqueKeysWithValues: Stem.allCases.enumerated().map { index, stem in
                            (
                                stem,
                                StemPreviewModel.previewPeaks(beat: 4 + Double(index), level: 0.9)
                            )
                        }))
            }
        }
        return model
    }
}
