import Foundation
import Library
import Observation

/// One window's export of practice mixes, and the sheet showing it: the
/// songs chosen, one after another, each with its options adapted to its
/// tuning, a song's failure listed while the rest go on, until the last
/// or Stop. It moves only by ``ExportRun``'s transitions.
@MainActor
@Observable
public final class ExportRunner {
    /// Exports one song with the options given, telling how many of its
    /// mixes are made of how many as it goes, and returns what it made.
    /// Stopped, it returns those made, which stay; failing partway, it
    /// throws ``SongExporter/Interrupted``, saying how far it got.
    public typealias ExportSong =
        @Sendable (Song, SongExporter.Options, @escaping @Sendable (Int, Int) -> Void)
        async throws -> SongExporter.Made

    /// The sheet, and the export it runs.
    public private(set) var run = ExportRun()

    @ObservationIgnored private let library: LibraryLocation
    @ObservationIgnored private let exportSong: ExportSong
    /// The export running, which Stop cancels.
    @ObservationIgnored private var work: Task<Void, Never>?
    /// The songs of the export last begun, as Export Again last found
    /// them, and its choices: what Copy Mixes To… copies the mixes of.
    @ObservationIgnored private var exported: (songs: [Song], options: SongExporter.Options) =
        ([], SongExporter.Options())
    /// The songs of the export last ended that failed, that Stop left
    /// unfinished or never reached, or whose mixes couldn't take their
    /// new artwork: what Export Again exports again.
    @ObservationIgnored private var unfinished: [Song.ID] = []
    /// The songs the export last ended never reached, as it was stopped:
    /// what Copy Mixes To… leaves out, and names.
    @ObservationIgnored private var notReached: [Song.ID] = []
    /// The mixes each song's export made, by file name, since the export
    /// last begun: those Export Again keeps, never made again, even where
    /// the export replaces the mixes made before it.
    @ObservationIgnored private var madeByExport: [Song.ID: Set<String>] = [:]
    /// The copy of its mixes running, which Stop cancels.
    @ObservationIgnored private var copyWork: Task<Void, Never>?

    /// Exports from `library` with ``SongExporter``, which puts the mixes
    /// made from tracks made again meanwhile in `trashItem`
    /// (``SongImporter/systemTrash`` in the app; a fake in tests).
    public convenience init(library: LibraryLocation, trashItem: @escaping SongExporter.Trash) {
        self.init(library: library) { song, options, progress in
            try await SongExporter(options: options, trashItem: trashItem).export(
                song, progress: progress)
        }
    }

    /// Exports from `library` with `exportSong`, a test's or a preview's.
    public init(library: LibraryLocation, exportSong: @escaping ExportSong) {
        self.library = library
        self.exportSong = exportSong
    }

    /// A runner whose sheet is open on `mode`, which exports nothing: a
    /// preview's.
    public static func showing(_ mode: ExportRun.Mode, library: LibraryLocation) -> ExportRunner {
        let runner = ExportRunner(library: library) { _, _, _ in
            SongExporter.Made(files: [], total: 0)
        }
        runner.run = ExportRun(openOn: mode)
        return runner
    }

    /// Opens the sheet on its choices, or on the export running.
    public func open() {
        run.open()
    }

    /// Exports `songs`, in order, with `options`: each song's mixes as
    /// counted for the sheet (``ExportPlan/mixesEach``), or none when they
    /// weren't yet. Returns the export's work, for a caller that waits for
    /// it to end. Refused off the sheet's choices.
    @discardableResult
    public func start(
        _ songs: [Song], options: SongExporter.Options, counted: [Song.ID: Int] = [:]
    ) throws(ExportRun.Refusal)
        -> Task<Void, Never>
    {
        let mixes = songs.reduce(0) { $0 + (counted[$1.id] ?? 0) }
        try run.start(songs: songs.map(\.name), mixes: mixes)
        exported = (songs, options)
        madeByExport = [:]
        return begin(songs, counted: counted, gone: [])
    }

    /// Runs the export of `songs` the run has begun, with the export's
    /// choices, saying first that `gone` are gone.
    private func begin(
        _ songs: [Song], counted: [Song.ID: Int], gone: [Song]
    ) -> Task<Void, Never> {
        let work = Task { await export(songs, counted: counted, gone: gone) }
        self.work = work
        return work
    }

    /// Exports the songs of the export ended that failed, that Stop
    /// left, or whose mixes couldn't take their new artwork, again, in
    /// order, as they are now among `current`, the library's songs, with
    /// its choices: Export Again, once a failure's
    /// cause is put right, makes only what they still miss, keeping the
    /// mixes the export made even where it replaces those made before,
    /// and says a song gone from `current` gone. Returns the export's
    /// work, for a caller that waits for it to end. Refused where none
    /// failed or was left (``ExportRun/startAgain(songs:)``).
    @discardableResult
    public func exportAgain(current: [Song]) throws(ExportRun.Refusal) -> Task<Void, Never> {
        let now = Dictionary(current.map { ($0.id, $0) }) { first, _ in first }
        let unexported = exported.songs.filter { unfinished.contains($0.id) }
        let again = unexported.compactMap { now[$0.id] }
        try run.startAgain(songs: again.map(\.name))
        exported.songs = exported.songs.map { now[$0.id] ?? $0 }
        return begin(again, counted: [:], gone: unexported.filter { now[$0.id] == nil })
    }

    /// Stops the export once the mix in hand is made, or the copy of its
    /// mixes once the mix in hand is copied; what is made or copied
    /// stays. Refused with nothing running (``ExportRun/stop()``).
    public func stop() throws(ExportRun.Refusal) {
        try run.stop()
        work?.cancel()
        copyWork?.cancel()
    }

    /// Closes the sheet, by Cancel or Done; refused while an export runs
    /// or stops.
    public func close() throws(ExportRun.Refusal) {
        try run.close()
    }

    /// Quit closed the sheet, which Quit cancelled brings back as it was
    /// (``ExportRun/putAway()``); refused while an export or a copy runs
    /// or stops.
    public func putAway() throws(ExportRun.Refusal) {
        try run.putAway()
    }

    /// Quit was cancelled: the sheet it put away opens as it was
    /// (``ExportRun/bringBack()``).
    public func bringBack() {
        run.bringBack()
    }

    private func export(_ songs: [Song], counted: [Song.ID: Int], gone: [Song]) async {
        let options = exported.options
        var report = ExportReport(songsExported: songs.count + gone.count)
        for song in gone {
            report.add(problem: ExportFailure.songGone.explanation(for: song.name))
        }
        var unfinished = gone.map(\.id)
        var reached = 0
        var made = 0
        var wasStopped = false
        for (index, song) in songs.enumerated() where !Task.isCancelled {
            reached = index + 1
            run.reach(song.name, number: index + 1, madeBefore: made)
            let songMade = await export(song, options, number: index + 1, into: &report)
            if songMade.ending != .whole || songMade.artworkNotPut { unfinished.append(song.id) }
            wasStopped = wasStopped || songMade.ending == .stopped
            run.settle(song: index + 1, made: songMade.count, counted: counted[song.id] ?? 0)
            made += songMade.count
        }
        notReached = songs.dropFirst(reached).map(\.id)
        if wasStopped || !notReached.isEmpty { report.stop() }
        self.unfinished = unfinished + notReached
        run.end(with: report, mixes: mixes(of: exported.songs))
        work = nil
    }

    /// What one song's export came to: the mixes it made, how it ended:
    /// every mix made, or some left as it was stopped or failed; and
    /// whether a mix couldn't take its new artwork, which Export Again
    /// tries again.
    private struct SongMade {
        enum Ending {
            case whole
            case stopped
            case failed
        }

        let count: Int
        let ending: Ending
        var artworkNotPut = false
    }

    /// Exports `song`, number `number`, adding to `report` what it made
    /// and why it failed, and noting the mixes made for Export Again to
    /// keep.
    private func export(
        _ song: Song, _ options: SongExporter.Options, number: Int,
        into report: inout ExportReport
    ) async -> SongMade {
        do {
            let mixes = try await export(song, options, number: number)
            report.add(filesMade: mixes.files.count)
            report.add(filesRenamed: mixes.renamed.count)
            report.add(filesGivenArtwork: mixes.givenArtwork.count)
            if let why = mixes.coverLeftOut { report.add(coverLeftOutOf: song.name, because: why) }
            report.add(
                artworkNotPutOn: mixes.artworkNotPut.map(\.lastPathComponent), of: song.name)
            note(mixes.files, of: song)
            return SongMade(
                count: mixes.files.count, ending: mixes.isWhole ? .whole : .stopped,
                artworkNotPut: !mixes.artworkNotPut.isEmpty)
        } catch is CancellationError {
            return SongMade(count: 0, ending: .stopped)
        } catch let interrupted as SongExporter.Interrupted {
            report.add(filesMade: interrupted.kept.count)
            report.add(
                problem: ExportFailure(interrupted).explanation(
                    for: song.name, made: interrupted.kept.count, of: interrupted.total))
            note(interrupted.kept, of: song)
            return SongMade(count: interrupted.done, ending: .failed)
        } catch {
            report.add(problem: ExportFailure(error).explanation(for: song.name))
            return SongMade(count: 0, ending: .failed)
        }
    }

    /// Notes `files`, mixes of `song` the export made, for Export Again
    /// to keep.
    private func note(_ files: [URL], of song: Song) {
        madeByExport[song.id, default: []].formUnion(files.map(\.lastPathComponent))
    }

    /// Exports `song`, number `number`, its mixes in standard tuning too
    /// if it was recorded down-tuned or with a capo, and returns how many
    /// were made.
    private func export(
        _ song: Song, _ base: SongExporter.Options, number: Int
    ) async throws -> SongExporter.Made {
        var options = base.adapted(to: song)
        options.keeps = madeByExport[song.id] ?? []
        // The export's work holds the runner until it ends, so its
        // progress can too.
        return try await exportSong(song, options) { done, total in
            Task { @MainActor in self.run.count(made: done, of: total, onSong: number) }
        }
    }

    /// Where the export's mixes are: one song's folder, for Show in
    /// Finder, none when it has none, or many songs', to copy into one.
    private func mixes(of songs: [Song]) -> ExportRun.Mixes {
        guard songs.count == 1, let song = songs.first else { return .ofSongs(.notCopied) }
        let mixes = SongFolder.mixes(in: song.folder)
        return FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false))
            ? .inFolder(mixes) : .none
    }

    /// Exports `songs` from the choices, as ``start(_:options:counted:)``
    /// does, then copies their mixes into `folder`, as
    /// ``copyMixes(into:)`` does: Copy Mixes To… where every mix is made,
    /// so the export makes none, but renames any made at another tempo.
    /// Stopped as it exports, nothing is copied. Returns the work, for a
    /// caller that waits for it to end. Refused off the choices.
    @discardableResult
    public func copyMixes(
        of songs: [Song], options: SongExporter.Options, counted: [Song.ID: Int] = [:],
        into folder: URL
    ) throws(ExportRun.Refusal) -> Task<Void, Never> {
        let export = try start(songs, options: options, counted: counted)
        return Task {
            await export.value
            guard case .finished(let report, .ofSongs(.notCopied)) = run.mode,
                !report.wasStopped
            else { return }
            do {
                await (try copyMixes(into: folder)).value
            } catch {
                // The sheet was closed as the export ended: nothing is
                // copied that it can't show.
            }
        }
    }

    /// Copies the mixes of the many-song export just ended into `folder`,
    /// each song's into a folder of its own named for it (``MixesCopy``),
    /// off the main actor: but for the songs a Stop left it never
    /// reaching, whose mixes weren't made, which its end names. Returns the copy's work, for a caller that
    /// waits for it to end. Refused with none to copy, or while a copy
    /// runs (``ExportRun/startCopy()``).
    @discardableResult
    public func copyMixes(into folder: URL) throws(ExportRun.Refusal) -> Task<Void, Never> {
        try run.startCopy()
        let (songs, options) = exported
        let reached = songs.filter { !notReached.contains($0.id) }
        let leftOut = songs.filter { notReached.contains($0.id) }.map(\.name)
        let work = Task {
            let copy = await MixesCopy.copy(
                reached, options: options, into: folder, notExported: leftOut
            ) { progress in
                Task { @MainActor in self.run.countCopy(progress) }
            }
            run.endCopy(with: copy)
            copyWork = nil
        }
        copyWork = work
        return work
    }
}
