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

    enum State: Equatable {
        case choosing
        case exporting(Progress)
        /// Done, stopped or not, with what it came to and where the mixes are.
        case finished(ExportReport, folder: URL?)
    }

    /// The song being exported, which of how many, and its mixes so far.
    struct Progress: Equatable {
        var song: String
        var songNumber = 1
        var songCount = 1
        var done = 0
        var total = 0
    }

    var isPresented = false
    var scope = Scope.song
    var format = AudioFileFormat.aac
    var makesSlowerCopies = true
    var matchesLoudness = true
    var replacesExisting = false
    private(set) var state = State.choosing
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
    /// switches to all songs when none is chosen).
    func present() {
        scope = .song
        state = .choosing
        isPresented = true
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

    func start(selected: Song?, all songs: [Song]) {
        let targets = targets(selected: selected, all: songs).all
        let base = options()
        state = .exporting(Progress(song: targets.first?.name ?? "", songCount: targets.count))
        work = Task {
            var report = ExportReport()
            for (index, song) in targets.enumerated() {
                guard !Task.isCancelled else { break }
                show(Progress(song: song.name, songNumber: index + 1, songCount: targets.count))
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
            state = .finished(
                report,
                folder: targets.count == 1
                    ? targets.first?.folder.appending(path: "mixes") : library.folder)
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
            Task { @MainActor in self.showMixes(done: done, total: total) }
        }.count
    }

    /// A song's tuning that couldn't be read, so it wasn't exported.
    struct TuningUnread: Error {
        let underlying: any Error
    }

    func cancel() {
        if case .exporting = state {
            work?.cancel()
        } else {
            isPresented = false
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

    private func show(_ progress: Progress) {
        guard case .exporting = state else { return }
        state = .exporting(progress)
    }

    private func showMixes(done: Int, total: Int) {
        guard case .exporting(var progress) = state else { return }
        progress.done = done
        progress.total = total
        state = .exporting(progress)
    }
}

extension ExportModel {
    /// The sheet's model already in `state`, for previews: its library is
    /// the sample songs' (``PreviewLibrary/folder``), whose folders it
    /// counts as holding no mixes yet, the first `retuned` songs not in
    /// standard tuning; and nothing is exported.
    static func preview(_ state: State = .choosing, retuned: Int = 0) -> ExportModel {
        let count: Count = { songs, _, options in
            previewPlan(songs, options: options, retuned: retuned)
        }
        let model = ExportModel(
            library: LibraryLocation(folder: PreviewLibrary.folder), count: count)
        model.state = state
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
