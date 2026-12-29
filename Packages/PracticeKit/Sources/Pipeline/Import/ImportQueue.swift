import Foundation
import Library
import PracticeVocabulary

/// The songs waiting to be imported, in order, and what has happened to
/// each: a song's modes, moved only by the transitions below. Imports run
/// one at a time: ``beginNext()`` begins the first song still waiting.
///
/// The person's commands (Stop, Don't Import, Import Again, Save Artwork
/// Again) throw a ``Refusal`` when the song isn't where they apply, as
/// when a row's button is pressed as its song moves on, and change
/// nothing. What the import's work reports (a stage, what was found, a
/// stem saved, how it ended) concerns only the song importing, and
/// leaves any other as it is.
public struct ImportQueue: Equatable, Sendable {
    /// How far a song importing has come.
    public struct Progress: Equatable, Sendable {
        /// The stage it is at.
        public var stage: ImportStage
        /// What analysis has found, once it has.
        public var found: ImportFindings?
        /// The stems saved so far, each as its file is written.
        public var savedStems: [Stem]

        /// Come as far as `stage`, having found `found` and saved
        /// `savedStems`.
        public init(
            stage: ImportStage = .reading, found: ImportFindings? = nil, savedStems: [Stem] = []
        ) {
            self.stage = stage
            self.found = found
            self.savedStems = savedStems
        }
    }

    /// The command that imports a song again, named for what it does.
    public enum Again: Equatable, Sendable {
        /// Imports the file, for a song the library doesn't have.
        case importAgain
        /// Makes again the separated tracks of `song`, which the library
        /// has, asked first, as "Import Again" there read as a second copy.
        case separateAgain(song: String)

        /// Its button's name, as a sentence names it.
        public var name: String {
            switch self {
            case .importAgain: "Import Again"
            case .separateAgain: "Separate Again"
            }
        }
    }

    /// One song file in the queue.
    public struct Item: Equatable, Identifiable, Sendable {
        /// The item's identity in the queue.
        public let id: UUID
        /// The file to import.
        public let file: URL
        /// What has happened to it.
        public fileprivate(set) var status: Status
        /// About how many bytes its separated tracks will take; nil when
        /// it can't be told.
        public let estimate: Int64?
        /// Why it may separate less cleanly, if it might.
        public fileprivate(set) var concerns: [SourceConcern]
        /// The song in the library it is, whose separated tracks importing
        /// it again replaces; nil until it is in the library. Kept while it
        /// is separated again, and after, as the library still has it,
        /// unless the song left the library meanwhile
        /// (``ImportFailure/songLeftTheLibrary``), or as its artwork was
        /// saved (``SongImporter/ArtworkFailure/songLeftTheLibrary``):
        /// then importing the file again makes it anew.
        public fileprivate(set) var songInLibrary: String?

        /// The command that imports it again, where that can help
        /// (``Status/canImportAgain``): for a song the library has, its
        /// tracks separated again.
        public var again: Again { songInLibrary.map(Again.separateAgain) ?? .importAgain }

        /// What VoiceOver says as its import fails for `failure`: a song
        /// the library has, and keeps, wasn't separated again, not "not
        /// imported".
        public func announcement(of failure: ImportFailure) -> String {
            let sentence = failure.explanation(naming: again)
            return switch again {
            case .importAgain:
                "\(file.deletingPathExtension().lastPathComponent) couldn't be imported. \(sentence)"
            case .separateAgain(let song): "\(song) couldn't be separated again. \(sentence)"
            }
        }

        /// The song from `file`, come as far as `status` says: a preview's,
        /// as the queue's own come only through ``ImportQueue/add(_:songInLibrary:estimate:)``.
        public init(
            file: URL, status: Status, estimate: Int64? = nil, concerns: [SourceConcern] = []
        ) {
            id = UUID()
            self.file = file
            self.status = status
            self.estimate = estimate
            self.concerns = concerns
            switch status {
            // Gone from the library as its artwork was saved, as the
            // queue leaves it (``noteArtworkUnsaved(_:because:)``).
            case .partlyImported(_, .artwork(_, let failure, _), _) where failure.songLeftTheLibrary:
                songInLibrary = nil
            case .imported(let song, _), .partlyImported(let song, _, _),
                .savingArtwork(let song, _, _), .alreadyInLibrary(let song):
                songInLibrary = song
            case .waiting, .importing, .stopping, .stopped, .failed: songInLibrary = nil
            }
        }
    }

    /// Why a command changed nothing: the song isn't where it applies.
    public enum Refusal: Error, Equatable, Sendable {
        /// The song isn't in the queue.
        case noSuchSong
        /// Stop, for a song not importing, or already stopping.
        case notImporting
        /// Stop, for a song being saved, which saving can't stop partway;
        /// Remove from List, for a song saving its artwork.
        case saving
        /// Don't Import or Remove from List, for the song importing.
        case importing
        /// Import Again or Save Artwork Again, where it can't help
        /// (``Status/canImportAgain``, ``Status/canSaveArtworkAgain``).
        case wouldNotHelp
    }

    /// Every song, in the order it was added.
    public private(set) var items: [Item] = []

    /// An empty queue.
    public init() {}

    /// A queue of `items` as they are: a preview's.
    public init(showing items: [Item]) {
        self.items = items
    }

    /// The song to import next: the first still waiting, unless one is
    /// importing now.
    public var next: Item? {
        guard !items.contains(where: { $0.status.progress != nil }) else { return nil }
        return items.first { $0.status == .waiting }
    }

    /// Whether any song is waiting, importing or stopping; one saving its
    /// artwork isn't, as it writes no tracks.
    public var isBusy: Bool { items.contains { !$0.status.isSettled } }

    /// Adds `files` to the end of the queue. A file already queued and not
    /// settled is not added twice; one whose song `songInLibrary` names,
    /// as the library has it, is marked so and never imported; and one
    /// that isn't audio or video is listed as failed, so the person sees
    /// why nothing happened. Each that is audio or video is given the
    /// space `estimate` says its tracks will take.
    public mutating func add(
        _ files: [URL], songInLibrary: (URL) -> String?, estimate: (URL) -> Int64? = { _ in nil }
    ) {
        for file in files {
            let queued = items.contains { $0.file == file && !$0.status.isSettled }
            guard !queued else { continue }
            let canImport = SongImporter.canImport(file)
            items.append(
                Item(
                    file: file, status: Self.status(of: file, songInLibrary),
                    estimate: canImport ? estimate(file) : nil))
        }
    }

    private static func status(of file: URL, _ songInLibrary: (URL) -> String?) -> Status {
        if SongImporter.isProtected(file) { return .failed(.protected) }
        guard SongImporter.canImport(file) else { return .failed(.notAudio) }
        return songInLibrary(file).map { .alreadyInLibrary(as: $0) } ?? .waiting
    }

    /// Begins importing the song ``next`` names, and returns it as it
    /// begins; nil when none waits, or one imports already. A song the
    /// library has come to have while it waited, as `songInLibrary` names
    /// it (imported in another window), is left alone, as one the library
    /// had when it was added is, and the next begins: importing it would
    /// separate it again unasked.
    public mutating func beginNext(songInLibrary: (URL) -> String? = { _ in nil }) -> Item? {
        while let next, let index = index(of: next.id) {
            if next.songInLibrary == nil, let song = songInLibrary(next.file) {
                items[index].status = .alreadyInLibrary(as: song)
                items[index].songInLibrary = song
                continue
            }
            items[index].status = .importing(Progress())
            return items[index]
        }
        return nil
    }

    /// The song `id`'s import reached `stage`.
    public mutating func reach(_ stage: ImportStage, for id: Item.ID) {
        updateProgress(of: id) { $0.stage = stage }
    }

    /// Analysis found `findings` about the song `id`, importing.
    public mutating func noteFound(_ findings: ImportFindings, for id: Item.ID) {
        updateProgress(of: id) { $0.found = findings }
    }

    /// The song `id`'s `stem` was saved into the library.
    public mutating func noteSaved(_ stem: Stem, for id: Item.ID) {
        updateProgress(of: id) { $0.savedStems.append(stem) }
    }

    /// The song `id`'s file may separate less cleanly, for `concerns`.
    public mutating func noteConcerns(_ concerns: [SourceConcern], for id: Item.ID) {
        guard let index = index(of: id) else { return }
        items[index].concerns = concerns
    }

    /// Stop, pressed for the song `id`: its work is to stop.
    public mutating func askToStop(_ id: Item.ID) throws(Refusal) {
        let index = try existing(id)
        guard case .importing(let progress) = items[index].status else { throw .notImporting }
        if case .saving = progress.stage { throw .saving }
        items[index].status = .stopping(progress)
    }

    /// The song `id`'s import ended with it in the library as `song`,
    /// whether or not Stop came too late to stop it.
    public mutating func noteImported(_ id: Item.ID, as song: String) {
        guard let index = index(of: id), let progress = items[index].status.progress else { return }
        items[index].status = .imported(as: song, found: progress.found)
        items[index].songInLibrary = song
    }

    /// The song `id`'s new tracks are in the library as `song`, but
    /// `unsaved` couldn't be saved with them: said so, whether or not Stop
    /// came too late to stop it, as the library isn't as it was.
    public mutating func notePartlyImported(
        _ id: Item.ID, as song: String, without unsaved: SongImporter.Unsaved
    ) {
        guard let index = index(of: id), let progress = items[index].status.progress else { return }
        items[index].status = .partlyImported(as: song, without: unsaved, found: progress.found)
        items[index].songInLibrary = song
    }

    /// The song `id`'s import stopped before it finished, leaving the
    /// library as it was.
    public mutating func noteStopped(_ id: Item.ID) {
        guard let index = index(of: id), items[index].status.progress != nil else { return }
        items[index].status = .stopped
    }

    /// The song `id`'s import failed, for `failure`; or, if Stop was
    /// pressed for it, stopped: its work ended for the Stop, whatever it
    /// threw, as a separation stopped may end in an error of its own,
    /// and saved nothing, as saving is never stopped.
    public mutating func noteFailed(_ id: Item.ID, because failure: ImportFailure) {
        guard let index = index(of: id) else { return }
        switch items[index].status {
        case .importing:
            items[index].status = .failed(failure)
            // Gone from the library: importing the file again makes it anew.
            if failure.songLeftTheLibrary { items[index].songInLibrary = nil }
        case .stopping: items[index].status = .stopped
        case .waiting, .imported, .partlyImported, .savingArtwork, .alreadyInLibrary, .stopped,
            .failed:
            return
        }
    }

    /// The model stopped being ready as the song `id` waited its turn to
    /// separate (another window's song found it damaged, or found it
    /// wouldn't start): it waits again, from the start, for the model; or,
    /// if Stop was pressed for it, it is stopped.
    public mutating func noteModelNotReady(_ id: Item.ID) {
        guard let index = index(of: id) else { return }
        switch items[index].status {
        case .importing: items[index].status = .waiting
        case .stopping: items[index].status = .stopped
        case .waiting, .imported, .partlyImported, .savingArtwork, .alreadyInLibrary, .stopped,
            .failed:
            return
        }
    }

    /// The library has come to have the song `id`'s file, as `song`,
    /// since it was listed: imported by another row or window. Importing
    /// it again now makes that song's tracks again (``Item/again``). Only
    /// a settled song's is noted; one waiting or importing goes on.
    public mutating func noteInLibrary(_ song: String, for id: Item.ID) {
        guard let index = index(of: id), items[index].status.isSettled else { return }
        items[index].songInLibrary = song
    }

    /// Takes the song `id` out of the queue: one waiting that the person
    /// doesn't want imported, or one finished with. A song in the library
    /// stays there. One saving its artwork waits the moment it takes, so
    /// what the save comes to has a row to say it.
    public mutating func leaveOut(_ id: Item.ID) throws(Refusal) {
        let index = try existing(id)
        switch items[index].status {
        case .importing, .stopping: throw .importing
        case .savingArtwork: throw .saving
        case .waiting, .imported, .partlyImported, .alreadyInLibrary, .stopped, .failed:
            items.remove(at: index)
        }
    }

    /// Puts a settled song back in line to import again, even one the
    /// library already has, where that can help (``Status/canImportAgain``).
    public mutating func importAgain(_ id: Item.ID) throws(Refusal) {
        let index = try existing(id)
        guard items[index].status.canImportAgain else { throw .wouldNotHelp }
        items[index].status = .waiting
    }

    /// Puts a song imported here back in line, to make its tracks again
    /// from its file, as Separate Again does where a track it saved
    /// can't be read. Refused for any other: imported whole, its tracks
    /// would only be made again the same, so the row offers it only for
    /// tracks that can't be read.
    public mutating func separateAgain(_ id: Item.ID) throws(Refusal) {
        let index = try existing(id)
        switch items[index].status {
        case .imported, .partlyImported:
            guard items[index].songInLibrary != nil else { throw .wouldNotHelp }
            items[index].status = .waiting
        // Saving its artwork, it waits for the moment that takes.
        case .waiting, .importing, .stopping, .savingArtwork, .alreadyInLibrary, .stopped, .failed:
            throw .wouldNotHelp
        }
    }

    /// Save Artwork Again, pressed for the song `id`, whose new tracks are
    /// in without their artwork: its artwork is being saved, from its
    /// file, into the song of the library it returns. Refused unless it
    /// can be (``Status/canSaveArtworkAgain``).
    @discardableResult
    public mutating func saveArtworkAgain(_ id: Item.ID) throws(Refusal) -> SongID {
        let index = try existing(id)
        guard items[index].status.canSaveArtworkAgain,
            case .partlyImported(let title, .artwork(let song, _, _), let found) =
                items[index].status
        else { throw .wouldNotHelp }
        items[index].status = .savingArtwork(as: title, of: song, found: found)
        return song
    }

    /// The song `id`'s artwork is saved: it is in the library whole.
    public mutating func noteArtworkSaved(_ id: Item.ID) {
        guard let index = index(of: id),
            case .savingArtwork(let title, _, let found) = items[index].status
        else { return }
        items[index].status = .imported(as: title, found: found)
    }

    /// The song `id`'s artwork, saved again, still isn't, for `failure`,
    /// which its row now says.
    public mutating func noteArtworkUnsaved(
        _ id: Item.ID, because failure: SongImporter.ArtworkFailure
    ) {
        guard let index = index(of: id),
            case .savingArtwork(let title, let song, let found) = items[index].status
        else { return }
        items[index].status = .partlyImported(
            as: title, without: .artwork(of: song, because: failure, tried: .again), found: found)
        // Gone from the library: importing the file again makes it anew.
        if failure.songLeftTheLibrary { items[index].songInLibrary = nil }
    }

    /// Takes every song finished with (``Status/isFinished``) out of the
    /// queue.
    public mutating func clearFinished() {
        items.removeAll { $0.status.isFinished }
    }

    private func index(of id: Item.ID) -> Int? {
        items.firstIndex { $0.id == id }
    }

    private func existing(_ id: Item.ID) throws(Refusal) -> Int {
        guard let index = index(of: id) else { throw .noSuchSong }
        return index
    }

    private mutating func updateProgress(of id: Item.ID, _ change: (inout Progress) -> Void) {
        guard let index = index(of: id) else { return }
        switch items[index].status {
        case .importing(var progress):
            change(&progress)
            items[index].status = .importing(progress)
        case .stopping(var progress):
            change(&progress)
            items[index].status = .stopping(progress)
        case .waiting, .imported, .partlyImported, .savingArtwork, .alreadyInLibrary, .stopped,
            .failed:
            return
        }
    }
}

extension ImportQueue {
    /// What has happened to one song.
    public enum Status: Equatable, Sendable {
        /// In line behind the songs before it.
        case waiting
        /// Importing now, this far.
        case importing(Progress)
        /// Importing still, this far, after Stop was pressed: its work
        /// stops at its next stage.
        case stopping(Progress)
        /// In the library, as `song`: the file's name, or a number after it
        /// beside another song of the name; with what analysis found.
        case imported(as: String, found: ImportFindings?)
        /// In the library, as `song`, its new tracks in, but `unsaved` not
        /// saved with them: said apart, as the song has changed.
        case partlyImported(as: String, without: SongImporter.Unsaved, found: ImportFindings?)
        /// In the library, as `song`, the library's song `of`, its new
        /// tracks in, its artwork being saved from its file: Save Artwork
        /// Again, which takes a moment.
        case savingArtwork(as: String, of: SongID, found: ImportFindings?)
        /// Left alone because the library already has it, as `song`.
        case alreadyInLibrary(as: String)
        /// Stopped by the person before it finished.
        case stopped
        /// Could not be imported, for this reason.
        case failed(ImportFailure)

        /// Whether its import is over, one way or another: nothing of it
        /// is waiting or under way. A song saving its artwork is settled,
        /// as that writes no tracks and takes a moment; the commands it
        /// rules out refuse it by name.
        public var isSettled: Bool {
            switch self {
            case .waiting, .importing, .stopping: false
            case .imported, .partlyImported, .savingArtwork, .alreadyInLibrary, .stopped, .failed:
                true
            }
        }

        /// Whether the person is finished with it: in the library, or
        /// failed for good, or in it without what its command can't save.
        /// A song stopped, or failed where importing it again may help,
        /// isn't: it waits for Import Again; nor is one without artwork Save
        /// Artwork Again can save.
        public var isFinished: Bool {
            switch self {
            case .imported, .alreadyInLibrary: true
            case .failed(let failure): !failure.canTryAgain
            case .partlyImported(_, let unsaved, _): !unsaved.canTryAgain
            case .waiting, .importing, .stopping, .stopped, .savingArtwork: false
            }
        }

        /// How far it has come, while it imports.
        public var progress: Progress? {
            switch self {
            case .importing(let progress), .stopping(let progress): progress
            case .waiting, .imported, .partlyImported, .savingArtwork, .alreadyInLibrary, .stopped,
                .failed:
                nil
            }
        }

        /// Whether importing it again can help: a song in the library can
        /// be repaired, a stopped one finished, and some failures may not
        /// happen twice. A song just imported would only be made again the
        /// same, and one without its artwork has it saved alone
        /// (``canSaveArtworkAgain``), unless the song left the library as
        /// it was: then the file is imported as a new song.
        public var canImportAgain: Bool {
            switch self {
            case .alreadyInLibrary, .stopped: true
            case .failed(let failure): failure.canTryAgain
            case .partlyImported(_, .artwork(_, let failure, _), _): failure.songLeftTheLibrary
            case .waiting, .importing, .stopping, .imported, .partlyImported, .savingArtwork: false
            }
        }

        /// Whether Save Artwork Again can save what it lacks: its artwork,
        /// unsaved with its new tracks, from a file that has it still.
        public var canSaveArtworkAgain: Bool {
            guard case .partlyImported(_, let unsaved, _) = self else { return false }
            return unsaved.canTryAgain
        }

        /// The song whose file had no artwork, for its row to offer a
        /// picture or another file of the person's own (Choose
        /// Artwork…); nil for any other.
        public var songWithoutArtwork: SongID? {
            guard case .partlyImported(_, .artwork(let song, .noArtwork, _), _) = self else {
                return nil
            }
            return song
        }

        /// Whether Stop can stop it: while it imports, before it is saved.
        /// Saving takes seconds and isn't stopped partway, so a library
        /// never keeps half a song.
        public var canStop: Bool {
            guard case .importing(let progress) = self else { return false }
            if case .saving = progress.stage { return false }
            return true
        }

        /// Whether it was imported here, not found in the library: its
        /// tracks in, all else saved or not.
        public var isImported: Bool {
            switch self {
            case .imported, .partlyImported, .savingArtwork: true
            case .waiting, .importing, .stopping, .alreadyInLibrary, .stopped, .failed: false
            }
        }
    }
}
