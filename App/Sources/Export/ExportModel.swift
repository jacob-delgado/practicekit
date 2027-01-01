import Analysis
import Audio
import Foundation
import Library
import Observation
import Pipeline
import PracticeVocabulary
import Tuner

/// The window's side of exporting practice mixes for one song or the
/// whole library: the person's choices, what they will make, and the
/// sheet's commands. The export itself is ``ExportRunner``'s.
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
    /// The export, and the sheet showing it.
    let runner: ExportRunner
    /// What the export will make with the choices made, as last counted;
    /// nil until the first count.
    private(set) var plan: ExportPlan?
    private let count: Count

    /// Counts what an export of some songs will make, reading their
    /// folders: ``SongExporter/plan(_:options:)``, or a preview's.
    typealias Count =
        @Sendable (ExportPlan.Songs, SongExporter.Options) async -> ExportPlan

    init(
        library: LibraryLocation, runner: ExportRunner? = nil,
        count: @escaping Count = SongExporter.plan
    ) {
        self.runner = runner ?? Self.appRunner(library: library)
        self.count = count
    }

    /// The app's export runner; under UI test, one the test holds
    /// (`UITestExport`), if it asks for one.
    private static func appRunner(library: LibraryLocation) -> ExportRunner {
        #if DEBUG
            if let held = UITestExport.heldRunner(library: library) { return held }
        #endif
        return ExportRunner(library: library, trashItem: AppTrash.moveItem)
    }

    /// Stops the export as the model goes, the window's content rebuilt
    /// for another library: no sheet is left to show it or stop it, and
    /// its mixes would go on into the library left. Choosing another
    /// library asked first about one running; one stopping finishes the
    /// mix in hand.
    isolated deinit {
        stop()
    }

    /// The sheet, and the export it runs.
    var run: ExportRun { runner.run }

    /// What the mixes to make differ by from the recording, a line each,
    /// as last counted, with the person practicing's tuner at `pitchOfA`,
    /// and an estimated tempo the names give, checked as `check` offers;
    /// none before the first count.
    func notices(
        tunerAt pitchOfA: PitchOfA, checkingTempo check: ExportPlan.TempoCheck
    )
        -> [String]
    {
        plan?.notices(tunerAt: pitchOfA.shownHertz, checkingTempo: check) ?? []
    }

    /// Opens the sheet ready for a new export of the chosen song (the sheet
    /// switches to all songs when none is chosen), or on the export
    /// running.
    func present() {
        runner.open()
        if run.mode == .choosing { scope = .song }
    }

    /// Whether the sheet is open, for it to show by. Its buttons close it
    /// (``close()``); SwiftUI closes it only as Quit begins, before Quit
    /// asks anything, so it is put away, for Quit cancelled to bring back
    /// (``bringBack()``).
    var isPresented: Bool {
        get { run.isOpen }
        set { if !newValue { putAway() } }
    }

    /// The songs to export: the chosen one, or every song that can play,
    /// with how many can't.
    private func targets(selected: Song?, all songs: [Song]) -> ExportPlan.Songs {
        if scope == .song, let selected { return .chosen(selected) }
        let playable = songs.filter(\.isPlayable)
        return .every(playable, cantPlay: songs.count - playable.count)
    }

    /// Counts what the export will make with the choices made, the last
    /// count kept meanwhile, so the sheet never blanks and shrinks as a
    /// choice changes; a count overtaken by a change of choice is
    /// dropped.
    func countFiles(selected: Song?, all songs: [Song]) async {
        let counted = await count(targets(selected: selected, all: songs), options())
        guard !Task.isCancelled else { return }
        plan = counted
    }

    /// Exports the songs chosen, from the sheet's choices: what its Export
    /// button rules out elsewhere is refused.
    func start(selected: Song?, all songs: [Song]) {
        do {
            try runner.start(
                targets(selected: selected, all: songs).all, options: options(),
                counted: plan?.mixesEach ?? [:])
        } catch {
            Mistake.report("Export was refused off the sheet's choices: \(error)")
        }
    }

    /// The sheet's Export Again: the songs of the export ended that
    /// failed, exported again as they are now among `songs`, the
    /// library's, with its choices, only what they miss made.
    func exportAgain(current songs: [Song]) {
        do {
            try runner.exportAgain(current: songs)
        } catch {
            Mistake.report("Export Again was refused off the sheet's buttons: \(error)")
        }
    }

    /// The sheet's Stop: the export ends once the mix in hand is made, or
    /// the copy of its mixes once the mix in hand is copied. Nothing
    /// happens with nothing to stop, as when Stop is pressed again before
    /// it dims, or as the export ends.
    func stop() {
        guard run.isStoppable else { return }
        do {
            try runner.stop()
        } catch {
            Mistake.report("Stop was refused with nothing to stop: \(error)")
        }
    }

    /// The sheet's Copy Mixes To…: copies many songs' mixes into `folder`,
    /// once their export has ended, or from the choices, every mix made,
    /// once it has run, and returns the songs' folders there, for Finder
    /// to show; none when it copied none, or was stopped. What its button
    /// rules out elsewhere is refused.
    func copyMixes(into folder: URL, selected: Song?, all songs: [Song]) async -> [URL] {
        let copy: Task<Void, Never>
        do {
            if case .choosing = run.mode {
                copy = try runner.copyMixes(
                    of: targets(selected: selected, all: songs).all, options: options(),
                    counted: plan?.mixesEach ?? [:], into: folder)
            } else {
                copy = try runner.copyMixes(into: folder)
            }
        } catch {
            Mistake.report("Copy Mixes To… was refused off the sheet's buttons: \(error)")
            return []
        }
        await copy.value
        guard case .finished(_, .ofSongs(.copied(let report))) = run.mode, !report.wasStopped
        else { return [] }
        return report.folders
    }

    /// The sheet's Cancel and Done, which close it.
    func close() {
        do {
            try runner.close()
        } catch {
            Mistake.report("The sheet was closed while its export ran: \(error)")
        }
    }

    /// Quit closed the sheet: kept as it was, for Quit cancelled to bring
    /// back. While the work goes on, the sheet refuses Quit.
    private func putAway() {
        do {
            try runner.putAway()
        } catch {
            Mistake.report("Quit closed the sheet while its export ran: \(error)")
        }
    }

    /// Quit was cancelled: the sheet it closed comes back as it was.
    func bringBack() {
        runner.bringBack()
    }

    private func options() -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = format
        options.slowerSpeeds = makesSlowerCopies ? [0.75] : []
        options.loudness = matchesLoudness ? Loudness(-16) : nil
        options.replacesExisting = replacesExisting
        return options
    }
}

extension ExportModel {
    /// The sheet's model open on `mode`, for previews: its library is the
    /// sample songs' (``PreviewLibrary/folder``), whose folders it counts
    /// as holding no mixes yet, the first `retuned` songs recorded a half
    /// step down, or, with `artworkChangedOn` or `renamed` mixes, every
    /// mix made, that many before their song's artwork changed, and
    /// `renamed` named for another tempo, `renamedUntimed` of them before
    /// their song had one; and nothing is exported.
    static func preview(
        _ mode: ExportRun.Mode = .choosing, retuned: Int = 0, offPitch: Int = 0,
        artworkChangedOn mixes: Int = 0, renamed: Int = 0, renamedUntimed: Int = 0
    ) -> ExportModel {
        let count: Count = { songs, options in
            let plan = previewPlan(songs, options: options, retuned: retuned, offPitch: offPitch)
            guard mixes > 0 || renamed > 0 else { return plan }
            return ExportPlan(
                songs: songs, slowerSpeeds: options.slowerSpeeds, toMake: 0,
                kept: plan.filesToMake, renamed: renamed, renamedUntimed: renamedUntimed,
                slowestRenamed: options.slowerSpeeds.min(), givenArtwork: mixes)
        }
        let library = LibraryLocation(folder: PreviewLibrary.folder)
        return ExportModel(
            library: library, runner: .showing(mode, library: library), count: count)
    }

    /// What exporting `songs` makes when none of their mixes is made yet,
    /// counted from the recipes as ``SongExporter`` makes them: the first
    /// `retuned` in E♭ standard, the last `offPitch` 22 cents flat.
    private nonisolated static func previewPlan(
        _ songs: ExportPlan.Songs, options: SongExporter.Options, retuned: Int, offPitch: Int
    ) -> ExportPlan {
        let speeds = options.slowerSpeeds.count
        let perSong = { (recipes: [MixRecipe]) in
            recipes.count + recipes.filter(\.isSlowed).count * speeds
        }
        let retunedSongs = min(retuned, songs.all.count)
        let toMake =
            perSong(MixRecipe.all) * songs.all.count
            + perSong(MixRecipe.all.filter(\.isTransposed)) * retunedSongs
        let halfStepDown = songs.all.prefix(retunedSongs).compactMap {
            ExportPlan.Retuning(SongTuning(tuning: .halfStepDown), of: $0.name)
        }
        let flat = songs.all.suffix(offPitch).compactMap {
            ExportPlan.OffPitch($0.name, recordedAt: RecordingPitch(offset: Semitones(-0.22)))
        }
        return ExportPlan(
            songs: songs, slowerSpeeds: options.slowerSpeeds, toMake: toMake, retuned: halfStepDown,
            offPitch: flat)
    }
}
