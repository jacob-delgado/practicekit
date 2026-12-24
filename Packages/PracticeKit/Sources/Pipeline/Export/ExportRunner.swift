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
    /// The songs of the export last ended that failed: what Export Again
    /// exports again.
    @ObservationIgnored private var failed: [Song.ID] = []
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

    /// Exports the songs of the export ended that failed again, as they
    /// are now among `current`, the library's songs, with its choices:
    /// Export Again, once a failure's cause is put right, makes only
    /// what they still miss, and says a song gone from `current` gone.
    /// Returns the export's work, for a caller that waits for it to end.
    /// Refused where no song failed (``ExportRun/startAgain(songs:)``).
    @discardableResult
    public func exportAgain(current: [Song]) throws(ExportRun.Refusal) -> Task<Void, Never> {
        let now = Dictionary(current.map { ($0.id, $0) }) { first, _ in first }
        let unexported = exported.songs.filter { failed.contains($0.id) }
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

    /// Quit: the export, or the copy of its mixes, running or stopping
    /// ends once the mix in hand is made or copied, and then the sheet
    /// closes, for PracticeKit to quit (``ExportRun/stopToQuit()``).
    /// Returns the work to wait for. Refused with none running or
    /// stopping.
    public func stopToQuit() throws(ExportRun.Refusal) -> Task<Void, Never>? {
        try run.stopToQuit()
        work?.cancel()
        copyWork?.cancel()
        return work ?? copyWork
    }

    /// Closes the sheet, by Cancel or Done; refused while an export runs
    /// or stops.
    public func close() throws(ExportRun.Refusal) {
        try run.close()
    }

    private func export(_ songs: [Song], counted: [Song.ID: Int], gone: [Song]) async {
        let options = exported.options
        var report = ExportReport()
        for song in gone {
            report.add(problem: ExportFailure.songGone.explanation(for: song.name))
        }
        var failed = gone.map(\.id)
        var made = 0
        var isWhole = true
        for (index, song) in songs.enumerated() {
            guard !Task.isCancelled else {
                isWhole = false
                break
            }
            run.reach(song.name, number: index + 1, madeBefore: made)
            let songMade: Int
            do {
                let mixes = try await export(song, options, number: index + 1)
                songMade = mixes.files.count
                report.add(filesMade: songMade)
                report.add(filesRenamed: mixes.renamed.count)
                isWhole = mixes.isWhole
            } catch is CancellationError {
                isWhole = false
                break
            } catch let interrupted as SongExporter.Interrupted {
                songMade = interrupted.done
                report.add(filesMade: interrupted.kept)
                report.add(
                    problem: ExportFailure(interrupted).explanation(
                        for: song.name, made: interrupted.kept, of: interrupted.total))
                failed.append(song.id)
            } catch {
                songMade = 0
                report.add(problem: ExportFailure(error).explanation(for: song.name))
                failed.append(song.id)
            }
            run.settle(song: index + 1, made: songMade, counted: counted[song.id] ?? 0)
            made += songMade
        }
        if !isWhole { report.stop() }
        self.failed = failed
        run.end(with: report, mixes: mixes(of: exported.songs))
        work = nil
    }

    /// Exports `song`, number `number`, its mixes in standard tuning too
    /// if it was recorded down-tuned or with a capo, and returns how many
    /// were made.
    private func export(
        _ song: Song, _ base: SongExporter.Options, number: Int
    ) async throws -> SongExporter.Made {
        let options = base.adapted(to: song)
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
    /// off the main actor. Returns the copy's work, for a caller that
    /// waits for it to end. Refused with none to copy, or while a copy
    /// runs (``ExportRun/startCopy()``).
    @discardableResult
    public func copyMixes(into folder: URL) throws(ExportRun.Refusal) -> Task<Void, Never> {
        try run.startCopy()
        let (songs, options) = exported
        let work = Task {
            let copy = await MixesCopy.copy(songs, options: options, into: folder) { progress in
                Task { @MainActor in self.run.countCopy(progress) }
            }
            run.endCopy(with: copy)
            copyWork = nil
        }
        copyWork = work
        return work
    }
}
