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
        let work = Task { await export(songs, options: options, counted: counted) }
        self.work = work
        return work
    }

    /// Stops the export once the mix in hand is made; the mixes made
    /// stay.
    public func stop() {
        run.stop()
        work?.cancel()
    }

    /// Closes the sheet, by Cancel or Done; refused while an export runs
    /// or stops.
    public func close() throws(ExportRun.Refusal) {
        try run.close()
    }

    private func export(
        _ songs: [Song], options: SongExporter.Options, counted: [Song.ID: Int]
    ) async {
        var report = ExportReport()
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
            } catch {
                songMade = 0
                report.add(problem: ExportFailure(error).explanation(for: song.name))
            }
            run.settle(song: index + 1, made: songMade, counted: counted[song.id] ?? 0)
            made += songMade
        }
        if !isWhole { report.stop() }
        run.end(with: report, folder: folder(showing: songs))
        work = nil
    }

    /// Exports `song`, number `number`, its mixes in standard tuning too
    /// if it was recorded down-tuned or with a capo, and returns how many
    /// were made.
    private func export(
        _ song: Song, _ base: SongExporter.Options, number: Int
    ) async throws -> SongExporter.Made {
        let options: SongExporter.Options
        do {
            options = try base.adapted(to: song, in: library)
        } catch {
            throw ExportFailure(tuningUnread: error)
        }
        // The export's work holds the runner until it ends, so its
        // progress can too.
        return try await exportSong(song, options) { done, total in
            Task { @MainActor in self.run.count(made: done, of: total, onSong: number) }
        }
    }

    /// The folder Show in Finder opens: one song's mixes, none when it
    /// has none, or many songs' library.
    private func folder(showing songs: [Song]) -> URL? {
        guard songs.count == 1, let song = songs.first else { return library.folder }
        let mixes = song.folder.appending(path: "mixes")
        return FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false))
            ? mixes : nil
    }
}
