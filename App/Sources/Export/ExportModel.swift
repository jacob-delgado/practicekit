import Analysis
import Audio
import Foundation
import Library
import Observation
import Pipeline

/// Exporting practice mixes for one song or the whole library, with the
/// person's choices and progress.
@MainActor
@Observable
final class ExportModel {
    enum Scope: Hashable {
        case song
        case library
    }

    var scope = Scope.song
    var format = AudioFileFormat.aac
    var makesSlowerCopies = true
    var matchesLoudness = true
    var replacesExisting = false
    /// The sheet, and the export it runs.
    private(set) var run = ExportRun()
    /// What the export will make with the choices made; nil while it is
    /// being counted.
    private(set) var plan: ExportPlan?
    private var work: Task<Void, Never>?
    private let library: LibraryLocation
    private let count: Count

    /// Counts what an export of some songs will make, reading their
    /// folders: ``SongExporter/plan(_:in:options:)``, or a preview's.
    typealias Count =
        @Sendable (ExportPlan.Songs, LibraryLocation, SongExporter.Options) async -> ExportPlan

    init(library: LibraryLocation, count: @escaping Count = SongExporter.plan) {
        self.library = library
        self.count = count
    }

    /// Opens the sheet ready for a new export of the chosen song (the sheet
    /// switches to all songs when none is chosen), or on the export
    /// running.
    func present() {
        run.open()
        if run.mode == .choosing { scope = .song }
    }

    /// Whether the sheet is open, for it to show by; closing it is Cancel.
    var isPresented: Bool {
        get { run.isOpen }
        set { if !newValue { cancel() } }
    }

    /// The songs to export: the chosen one, or every song that can play,
    /// with how many can't.
    private func targets(selected: Song?, all songs: [Song]) -> ExportPlan.Songs {
        if scope == .song, let selected { return .chosen(selected) }
        let playable = songs.filter(\.isPlayable)
        return .every(playable, cantPlay: songs.count - playable.count)
    }

    /// Counts what the export will make with the choices made, saying
    /// nothing meanwhile; a count overtaken by a change of choice is
    /// dropped.
    func countFiles(selected: Song?, all songs: [Song]) async {
        plan = nil
        let counted = await count(targets(selected: selected, all: songs), library, options())
        guard !Task.isCancelled else { return }
        plan = counted
    }

    /// Exports the songs chosen, from the sheet's choices: what its Export
    /// button rules out elsewhere is refused.
    func start(selected: Song?, all songs: [Song]) {
        let targets = targets(selected: selected, all: songs).all
        do {
            try run.start(songs: targets.map(\.name))
        } catch {
            Mistake.report("Export was refused off the sheet's choices: \(error)")
            return
        }
        let base = options()
        work = Task {
            var report = ExportReport()
            for (index, song) in targets.enumerated() {
                guard !Task.isCancelled else { break }
                run.reach(song.name, number: index + 1)
                do {
                    report.add(filesMade: try await export(song, base))
                } catch is CancellationError {
                    break
                } catch {
                    // One song's failure is listed; the rest still export.
                    report.add(problem: Self.describe(error, exporting: song))
                }
            }
            if Task.isCancelled { report.stop() }
            run.end(
                with: report,
                folder: targets.count == 1
                    ? targets.first?.folder.appending(path: "mixes") : library.folder)
            work = nil
        }
    }

    /// Exports `song`'s mixes, in standard tuning if it was recorded
    /// down-tuned or with a capo (transpose.txt is read once, into its
    /// tuning), and returns how many mixes were made.
    private func export(_ song: Song, _ base: SongExporter.Options) async throws -> Int {
        let options: SongExporter.Options
        do {
            options = try base.adapted(to: song, in: library)
        } catch {
            throw TuningUnread(underlying: error)
        }
        // The export's task holds the model until it ends, so its progress
        // can too.
        return try await SongExporter(options: options).export(song) { done, total in
            Task { @MainActor in self.run.count(made: done, of: total) }
        }.count
    }

    /// A song's tuning that couldn't be read, so it wasn't exported.
    struct TuningUnread: Error {
        let underlying: any Error
    }

    /// Stops the export running, or else closes the sheet: its Stop,
    /// Cancel and Done.
    func cancel() {
        if case .exporting = run.mode {
            work?.cancel()
            return
        }
        do {
            try run.close()
        } catch {
            Mistake.report("The sheet was refused its closing off an export: \(error)")
        }
    }

    private func options() -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = format
        options.slowerSpeeds = makesSlowerCopies ? [0.75] : []
        options.loudness = matchesLoudness ? Loudness(-16) : nil
        options.replacesExisting = replacesExisting
        return options
    }

    /// What to say when `song` couldn't be exported, and what to do.
    static func describe(_ error: any Error, exporting song: Song) -> String {
        switch error {
        case let unread as TuningUnread:
            if case SongFile.Failure.damaged(let name) = unread.underlying {
                return "\(song.name)'s tuning was damaged, so it wasn't exported. The damaged "
                    + "file is kept beside the song as \(name). Open the song to set its tuning, "
                    + "then export again."
            }
            return "\(song.name)'s tuning couldn't be read, so it wasn't exported. Check that "
                + "your library's drive is connected, then export again."
        case SongExporter.Failure.mixesNotRead:
            return "\(song.name)'s mixes folder couldn't be read, so it wasn't exported. "
                + "Check that your library's drive is connected, then export again."
        default:
            return "\(song.name) couldn't be exported. Import it again, then export."
        }
    }

}

extension ExportModel {
    /// The sheet's model open on `mode`, for previews: its library is the
    /// sample songs' (``PreviewLibrary/folder``), whose folders it counts
    /// as holding no mixes yet, the first `retuned` songs not in standard
    /// tuning; and nothing is exported.
    static func preview(_ mode: ExportRun.Mode = .choosing, retuned: Int = 0) -> ExportModel {
        let count: Count = { songs, _, options in
            previewPlan(songs, options: options, retuned: retuned)
        }
        let model = ExportModel(
            library: LibraryLocation(folder: PreviewLibrary.folder), count: count)
        model.run = ExportRun(openOn: mode)
        return model
    }

    /// What exporting `songs` makes when none of their mixes is made yet,
    /// counted from the recipes as ``SongExporter`` makes them.
    private nonisolated static func previewPlan(
        _ songs: ExportPlan.Songs, options: SongExporter.Options, retuned: Int
    ) -> ExportPlan {
        let speeds = options.slowerSpeeds.count
        let perSong = { (recipes: [MixRecipe]) in
            recipes.count + recipes.filter(\.isSlowed).count * speeds
        }
        let retunedSongs = min(retuned, songs.all.count)
        let toMake =
            perSong(MixRecipe.all) * songs.all.count
            + perSong(MixRecipe.all.filter(\.isTransposed)) * retunedSongs
        return ExportPlan(
            songs: songs, slowerSpeeds: options.slowerSpeeds, toMake: toMake,
            retuned: retunedSongs)
    }
}
