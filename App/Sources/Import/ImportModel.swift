import Accessibility
import Foundation
import Library
import Observation
import Pipeline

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
    /// Whether the panel to choose files to import is open; closed, it
    /// asks for no song's file any longer.
    var isChoosingFiles = false {
        didSet { if !isChoosingFiles { choosingFileOf = nil } }
    }
    /// The song whose file the panel asks for, by name: Import Again… on a
    /// song that can't play. Nil when it asks for any songs.
    private(set) var choosingFileOf: String?
    var isAskingToDownload = false
    let separation: SeparationModel
    var onImported: () -> Void = {}

    private let library: LibraryLocation
    private let importer: SongImporter
    private let notifier: any ReadyNotifying
    private var runner: Task<Void, Never>?
    private var current: (id: ImportQueue.Item.ID, work: Task<URL, any Error>)?

    init(
        library: LibraryLocation, separation: SeparationModel,
        notifier: any ReadyNotifying = ReadyNotifier()
    ) {
        self.library = library
        self.separation = separation
        self.notifier = notifier
        importer = SongImporter(
            library: library, separator: LoadOnFirstUseSeparator(model: separation))
    }

    /// Opens the panel to choose songs to import.
    func chooseFiles() {
        choosingFileOf = nil
        isChoosingFiles = true
    }

    /// Opens the panel to choose the file the song `name` came from,
    /// saying so in it.
    func chooseFile(of name: String) {
        isChoosingFiles = true
        choosingFileOf = name
    }

    /// What the panel says, when it asks for one song's file.
    var panelMessage: String? {
        choosingFileOf.map { "Choose the file “\($0)” came from." }
    }

    /// Whether any song is waiting or importing.
    var isBusy: Bool { queue.items.contains { !$0.status.isSettled } }

    /// Queues `files` and starts importing. Files that are not audio are
    /// listed as failed so the person sees why nothing happened.
    func add(_ files: [URL]) {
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

    /// Stops the song `id` if it is importing now. Its import is cancelled,
    /// leaving the library as it was; one that finished meanwhile stays
    /// finished.
    func stop(_ id: ImportQueue.Item.ID) {
        guard current?.id == id else { return }
        current?.work.cancel()
    }

    /// Takes the song `id` off the list: a finished one, or one waiting
    /// that the person doesn't want imported. A song in the library stays.
    func remove(_ id: ImportQueue.Item.ID) {
        guard current?.id != id else { return }
        queue.remove(id)
        estimates[id] = nil
        concerns[id] = nil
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

    /// Asks to notify: the system asks the person the first time, and
    /// after that answers as they did, or as System Settings now says.
    func askToNotify() async {
        notificationsBlocked = !(await notifier.requestPermission())
    }

    /// The space free on the library's disk, as last measured: when the
    /// Import screen shows and after each song, not on every redraw of a
    /// progress bar. Nil until measured, or when the disk won't say.
    private(set) var freeBytes: Int64?

    /// Measures the space free on the library's disk again, off the main
    /// actor.
    func measureFreeSpace() async {
        freeBytes = await library.freeBytes()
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
        if let freeBytes {
            parts.append("\(freeBytes.formatted(.byteCount(style: .file))) is available.")
        }
        return parts.joined(separator: " ")
    }

    private func run() {
        guard runner == nil else { return }
        runner = Task {
            let activity =
                AppSettings.store.object(forKey: Setting.keepAwake) as? Bool ?? true
                ? ProcessInfo.processInfo.beginActivity(
                    options: [.userInitiated, .idleSystemSleepDisabled], reason: "Importing songs")
                : nil
            while let item = queue.next {
                await importSong(item)
                await measureFreeSpace()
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
            imported[id] = StemPreviewModel(folder: folder)
            queue.update(id, to: .imported(as: folder.lastPathComponent))
            onImported()
            say("\(folder.lastPathComponent) is in your library.")
            if AppSettings.store.bool(forKey: Setting.notify) {
                await notifier.announce(folder.lastPathComponent)
            }
        } catch is CancellationError {
            queue.update(id, to: .stopped)
        } catch {
            let failure = ImportFailure(error)
            if failure == .modelUnavailable { await separation.discardDamagedModel() }
            queue.update(id, to: .failed(failure))
            let name = item.file.deletingPathExtension().lastPathComponent
            say("\(name) couldn't be imported. \(failure.explanation)")
        }
        current = nil
    }

    /// Tells VoiceOver how an import ended, once, as it ends: the person
    /// is often on another screen, playing, by then. A song the person
    /// stopped isn't said; they know.
    private func say(_ sentence: String) {
        AccessibilityNotification.Announcement(sentence).post()
    }

    private func show(_ stage: ImportStage, for id: ImportQueue.Item.ID) {
        guard current?.id == id,
            case .importing = queue.items.first(where: { $0.id == id })?.status
        else { return }
        queue.update(id, to: .importing(stage))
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
    /// read, separated or saved, an imported song's instruments are sample
    /// shapes, and notifications are allowed or not as
    /// `notificationsAllowed` says, without asking the system: as if it
    /// had been asked, as a static render never runs the view's task.
    static func preview(
        _ songs: [PreviewSong] = [],
        separation: SeparationModel.State = .ready(PreviewLibrary.folder),
        notificationsAllowed: Bool = true
    ) -> ImportModel {
        let model = ImportModel(
            library: LibraryLocation(folder: PreviewLibrary.folder),
            separation: SeparationModel(showing: separation),
            notifier: PreviewNotifier(isAllowed: notificationsAllowed))
        model.notificationsBlocked = !notificationsAllowed
        let downloads = URL(filePath: "/Previews/Downloads", directoryHint: .isDirectory)
        model.queue.add(songs.map { downloads.appending(path: $0.file) }) { _ in nil }
        for (item, song) in zip(model.queue.items, songs) {
            model.queue.update(item.id, to: song.status)
            model.estimates[item.id] = song.estimate
            model.concerns[item.id] = song.concerns.isEmpty ? nil : song.concerns
            model.found[item.id] = song.found
            model.savedStems[item.id] = song.savedStems.isEmpty ? nil : song.savedStems
            if song.status.isImported {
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
