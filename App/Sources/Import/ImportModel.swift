import Accessibility
import AppKit
import AudioEngine
import Foundation
import Library
import Observation
import Pipeline
import PracticeVocabulary

/// One window's importing: the songs it imports (``ImportRunner``), the
/// panel to choose them, each imported song's instruments to hear, and
/// keeping the person informed as each ends.
@MainActor
@Observable
final class ImportModel {
    /// The songs, imported one at a time.
    let runner: ImportRunner
    /// The window's closing, watched to end its importing.
    @ObservationIgnored private var closing: (any NSObjectProtocol)?
    /// Each imported song's instruments, for hearing them.
    private(set) var previews: [ImportQueue.Item.ID: StemPreviewModel] = [:]
    /// Whether each imported song has Match Your Tuner on, as the person
    /// practicing set it up, read as it arrives: a song separated again
    /// keeps their setup, which its found pitch's words follow.
    private(set) var matchesTuner: [ImportQueue.Item.ID: Bool] = [:]
    /// Whether the panel to choose files to import is open; closed, it
    /// asks for no song's file any longer.
    var isChoosingFiles = false {
        didSet { if !isChoosingFiles { choosingFileOf = nil } }
    }
    /// The song whose file the panel asks for, by name: Import Again… on a
    /// song that can't play. Nil when it asks for any songs.
    private(set) var choosingFileOf: String?
    var onImported: () -> Void = {}

    private let library: LibraryLocation
    private let notifier: any ReadyNotifying
    /// Whether the person practicing has Match Your Tuner on for a song.
    private let correctsTuning: @MainActor (SongID) -> Bool
    /// Where songs are saved, in words, worked out once: the library is
    /// the model's for its life, and the screen redraws on each progress
    /// report.
    private let whereSaved: String
    /// Whether the library's disk has a Trash, for what Separate Again
    /// says becomes of a song's mixes: most have, so taken to until known
    /// (``lookForTheTrash()``).
    private(set) var libraryHasTrash = true

    /// A window's importing into `library`, the songs kept by `songs`,
    /// separated by the app's `separation` model, its endings told by
    /// `notifier`; `correctsTuning` says whether the person practicing has
    /// Match Your Tuner on for a song.
    convenience init(
        library: LibraryLocation, songs: any ImportedSongs, separation: SeparationModel,
        notifier: any ReadyNotifying = ReadyNotifier(),
        correctsTuning: @escaping @MainActor (SongID) -> Bool
    ) {
        self.init(
            runner: ImportRunner(
                library: library, songs: songs, separation: separation,
                trashItem: AppTrash.moveItem, trashHolds: AppTrash.holds
            ) {
                AppSettings.store.object(forKey: AppSettings.importKeepsMacAwake) as? Bool ?? true
            }, library: library, notifier: notifier, correctsTuning: correctsTuning)
    }

    private init(
        runner: ImportRunner, library: LibraryLocation, notifier: any ReadyNotifying,
        correctsTuning: @escaping @MainActor (SongID) -> Bool
    ) {
        self.runner = runner
        self.library = library
        self.notifier = notifier
        self.correctsTuning = correctsTuning
        whereSaved = Self.whereSaved(in: library)
        runner.onEnded = { [weak self] item, ending in await self?.ended(item, ending) }
    }

    /// The songs, and what has happened to each.
    var queue: ImportQueue { runner.queue }
    /// Whether the window's import ended as the window closed.
    var isClosed: Bool { runner.isClosed }
    var separation: SeparationModel { runner.separation }

    var isAskingToDownload: Bool {
        get { runner.isAskingToDownload }
        set { runner.isAskingToDownload = newValue }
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
    var isBusy: Bool { runner.isBusy }

    /// Queues `files` and starts importing. Files that are not audio are
    /// listed as failed so the person sees why nothing happened.
    func add(_ files: [URL]) {
        runner.add(files)
    }

    /// Puts back, or clears away, what imports left in the library as the
    /// app quit, crashed or lost power, and returns what it did.
    func sweepEarlierLaunches() async -> SweptTracks {
        await runner.sweepEarlierLaunches()
    }

    /// Ends the window's importing as `window` closes: songs waiting stay
    /// unimported, and the song importing stops, as no row is left to show
    /// it or stop it. Not as the window disappears, which SwiftUI doesn't
    /// promise is only as it closes; nor only as the model goes: the last
    /// window's model stays until another window opens.
    func endImports(whenClosing window: NSWindow) {
        if let closing { NotificationCenter.default.removeObserver(closing) }
        closing = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [runner] _ in
            MainActor.assumeIsolated { runner.close() }
        }
    }

    /// Ends the window's importing as the model goes: as the window is made
    /// again for another library, or closes.
    isolated deinit {
        if let closing { NotificationCenter.default.removeObserver(closing) }
        runner.close()
    }

    func downloadModel() {
        Task { [runner] in await runner.downloadModel() }
    }

    func stop(_ id: ImportQueue.Item.ID) {
        runner.stop(id)
    }

    /// Takes the song `id` off the list: a finished one, or one waiting
    /// that the person doesn't want imported. A song in the library stays.
    func remove(_ id: ImportQueue.Item.ID) {
        runner.remove(id)
        letGoOfPreviewsOffTheList()
    }

    func importAgain(_ id: ImportQueue.Item.ID) -> ImportRunner.AgainAnswer {
        runner.importAgain(id)
    }

    /// Makes the tracks of the song `id`, imported here, again from its
    /// file: what the note on its tracks that can't be read offers, and
    /// what its button rules out elsewhere is refused.
    func separateAgain(_ id: ImportQueue.Item.ID) {
        do {
            try runner.separateAgain(id)
        } catch {
            Mistake.report("Separate Again was refused off the note on its tracks: \(error)")
        }
    }

    /// Saves the artwork of the song `id`, whose new tracks came in
    /// without it, from its file, in a moment, and says how that went:
    /// what its button rules out elsewhere is refused.
    func saveArtworkAgain(_ id: ImportQueue.Item.ID) {
        let saving: Task<ImportRunner.ArtworkAnswer, Never>
        do {
            saving = try runner.saveArtworkAgain(id)
        } catch {
            Mistake.report("Save Artwork Again was refused off its row: \(error)")
            return
        }
        Task {
            let answer = await saving.value
            // Looked at again, the library carries when the cover was
            // written, so each view of it draws the new one.
            if case .saved = answer { onImported() }
            say(answer.announcement)
        }
    }

    func clearFinished() {
        runner.clearFinished()
        letGoOfPreviewsOffTheList()
    }

    /// Stops and lets go of the instruments of each song no longer on the
    /// list, which no row is left to play or stop.
    private func letGoOfPreviewsOffTheList() {
        let listed = Set(queue.items.map(\.id))
        for (id, preview) in previews where !listed.contains(id) {
            preview.stop()
            previews[id] = nil
        }
        matchesTuner = matchesTuner.filter { listed.contains($0.key) }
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
    /// progress bar, with the separator's download still to come then,
    /// and the disk, read with it as one, so a shortage and its button
    /// never name different disks. Nil until measured, or when the disk
    /// won't say.
    private(set) var freeSpace: ImportSpace.Measured?
    /// Whether the separator's download comes onto the library's disk, so
    /// its space counts there: most libraries are on the Mac itself, as
    /// the separator is, so taken to until measured.
    private(set) var separatorDownloadsOntoTheLibraryDisk = true
    /// The disk the library is on, as last measured with the space free:
    /// where a shortage's button frees space. Nil until measured, or when
    /// the disk won't say.
    var libraryDisk: LibraryLocation.Disk? { freeSpace?.disk }

    /// Finds whether the library's disk has a Trash, off the main actor,
    /// once for the window: SwiftUI makes and drops models as views are
    /// made, and this reads the disk.
    func lookForTheTrash() async {
        libraryHasTrash = await library.hasTrash()
    }

    /// Measures the space free on the library's disk again, off the main
    /// actor, with what was still to come of the separator's download
    /// onto it then, which then comes out of it as it downloads.
    func measureFreeSpace() async {
        if let folder = separation.folder {
            separatorDownloadsOntoTheLibraryDisk = await library.isOnTheDisk(of: folder)
        }
        let free = await library.freeBytes()
        let disk = await library.disk()
        freeSpace = free.map {
            ImportSpace.Measured(free: $0, separatorToCome: separatorToCome, on: disk)
        }
    }

    /// The bytes of the separator's download still to come onto the
    /// library's disk.
    private var separatorToCome: Int64 {
        separatorDownloadsOntoTheLibraryDisk ? separation.downloadStillToCome : 0
    }

    /// How Show in Finder shows the library: its folder, or the nearest
    /// folder above it there is where it can't be reached.
    var libraryInFinder: LibraryLocation.InFinder { library.inFinder }

    /// Where songs are saved, in words.
    var savedWhere: String { whereSaved }

    /// Whether the songs waiting fit in the space free on the library's
    /// disk, with the separator's download when it is still to come
    /// there: what is short, and what to do, only when they don't.
    var spaceShortage: String? {
        let songs = queue.items.filter { !$0.status.isSettled }.compactMap(\.estimate)
            .reduce(0, +)
        return ImportSpace(songs: songs, separator: separatorToCome, measured: freeSpace).shortage
    }

    /// Where songs are saved in `library`, in words: the folder and the
    /// folder it is in, by name, as Finder shows them, not a path.
    private static func whereSaved(in library: LibraryLocation) -> String {
        let fileManager = FileManager.default
        let folder = library.folder
        let parent = folder.deletingLastPathComponent()
        let music = fileManager.urls(for: .musicDirectory, in: .userDomainMask).first
        let within =
            parent.standardizedFileURL == music?.standardizedFileURL
            ? "your Music folder"
            : "“\(fileManager.displayName(atPath: parent.path(percentEncoded: false)))”"
        let name = fileManager.displayName(atPath: folder.path(percentEncoded: false))
        return "Songs are saved in the “\(name)” folder in \(within)."
    }

    /// Shows an imported song's instruments and tells the person how a
    /// song's import ended, then measures the space left.
    private func ended(_ item: ImportQueue.Item, _ ending: ImportEnding) async {
        switch ending {
        case .imported(let song):
            await arrived(
                item, as: song, said: "\(song.title) is in your library.", notifying: ending.notice)
        case .partlyImported(let song, let unsaved):
            #if DEBUG
                if UITestLibrary.isActive {
                    await UITestImport.clearTheWayForTheCover(of: song, from: item.file)
                }
            #endif
            await arrived(
                item, as: song, said: "\(song.title): \(unsaved.explanation)",
                notifying: ending.notice)
        case .stopped: break
        case .failed(let failure): say(item.announcement(of: failure))
        }
        await measureFreeSpace()
    }

    /// Shows `item`'s instruments, imported as `song`, says `sentence`,
    /// and posts `notice`, if the person asked to be told.
    private func arrived(
        _ item: ImportQueue.Item, as song: SavedSong, said sentence: String,
        notifying notice: ImportNotice?
    ) async {
        #if DEBUG
            if UITestLibrary.isActive { UITestImport.damageAStem(of: song.stems) }
        #endif
        previews[item.id] = StemPreviewModel(song.stems)
        let id = SongID(folderName: song.folder.lastPathComponent)
        matchesTuner[item.id] = id.map(correctsTuning) ?? SongSettings().correctsTuning
        onImported()
        say(sentence)
        if let notice, AppSettings.store.bool(forKey: AppSettings.importNotifiesWhenReady) {
            await notifier.announce(notice)
        }
    }

    /// Tells VoiceOver how an import ended, once, as it ends: the person
    /// is often on another screen, playing, by then. A song the person
    /// stopped isn't said; they know.
    private func say(_ sentence: String) {
        AccessibilityNotification.Announcement(sentence).post()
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
        notificationsAllowed: Bool = true, free: Int64? = nil,
        disk: LibraryLocation.Disk? = .startup
    ) -> ImportModel {
        let library = LibraryLocation(folder: PreviewLibrary.folder)
        let downloads = URL(filePath: "/Previews/Downloads", directoryHint: .isDirectory)
        let queue = ImportQueue(
            showing: songs.map {
                ImportQueue.Item(
                    file: downloads.appending(path: $0.file), status: $0.status,
                    estimate: $0.estimate, concerns: $0.concerns)
            })
        let model = ImportModel(
            runner: .showing(
                queue, library: library, separation: SeparationModel(showing: separation)),
            library: library, notifier: PreviewNotifier(isAllowed: notificationsAllowed),
            correctsTuning: { _ in SongSettings().correctsTuning })
        model.notificationsBlocked = !notificationsAllowed
        model.freeSpace = free.map {
            ImportSpace.Measured(free: $0, separatorToCome: model.separatorToCome, on: disk)
        }
        for item in queue.items where item.status.isImported {
            model.previews[item.id] = .preview(
                peaks: Dictionary(
                    uniqueKeysWithValues: Stem.allCases.enumerated().map { index, stem in
                        (stem, StemPreviewModel.previewPeaks(beat: 4 + Double(index), level: 0.9))
                    }))
        }
        return model
    }
}
