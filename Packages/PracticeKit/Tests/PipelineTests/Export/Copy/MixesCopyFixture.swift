import Foundation
import Library
import Pipeline
import PracticeVocabulary

/// Songs whose export has made their mixes, a few bytes each, and a
/// folder the person chose to copy them into: what the copy's suites
/// share.
@MainActor
enum MixesCopyFixture {
    enum Failure: Error {
        case notCopied(String)
    }

    /// A song titled `title` with a folder of its own in `workspace`'s
    /// library, and no stems: what a fake export needs.
    static func song(_ title: String, in workspace: Workspace) throws -> Song {
        let id = SongID()
        let folder = SongFolder.folder(of: id, in: workspace.library)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return Song.untracked(id, in: folder, titled: title)
    }

    static func options() -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = .flac
        options.slowerSpeeds = []
        return options
    }

    /// The mixes one song's export makes, each named as the exporter
    /// names it.
    nonisolated static let mixesEach = MixRecipe.all.count

    /// A runner whose export writes each song's mixes, a few bytes each
    /// naming the song and the mix, and has ended on `songs`.
    static func exported(
        _ songs: [Song], in workspace: Workspace
    ) async throws
        -> ExportRunner
    {
        let runner = runner(in: workspace)
        runner.open()
        try await runner.start(songs, options: options()).value
        return runner
    }

    /// A runner whose export writes each song's mixes, a few bytes each
    /// naming the song and the mix.
    static func runner(in workspace: Workspace) -> ExportRunner {
        ExportRunner(library: workspace.library) { song, options, _ in
            let mixes = SongFolder.mixes(in: song.folder)
            try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
            let files = try ExportVariant.all(
                transpose: options.transpose, speeds: options.slowerSpeeds
            )
            .map { variant in
                let name = variant.fileName(
                    title: song.name, tempo: song.tempo.bpm,
                    fileExtension: options.format.fileExtension)
                let file = mixes.appending(path: name)
                try Data("\(song.name): \(variant.label)".utf8).write(to: file)
                return file
            }
            return SongExporter.Made(files: files, total: files.count)
        }
    }

    /// A runner whose export makes nothing, every mix made already, but
    /// for the song titled `stopped`, on reaching which Stop is pressed.
    static func runner(in workspace: Workspace, stoppingAt stopped: String) -> ExportRunner {
        let pressed = StopPressed()
        let runner = ExportRunner(library: workspace.library) { song, _, _ in
            let stops = song.name == stopped
            if stops { try await MainActor.run { try pressed.runner?.stop() } }
            return SongExporter.Made(files: [], total: stops ? 1 : 0)
        }
        pressed.runner = runner
        return runner
    }

    /// The runner whose Stop a fake export presses.
    @MainActor
    private final class StopPressed {
        weak var runner: ExportRunner?
    }

    /// The copy's report, once it has ended.
    static func copied(_ runner: ExportRunner) throws -> MixesCopy.Report {
        guard case .finished(_, .ofSongs(.copied(let report))) = runner.run.mode else {
            throw Failure.notCopied("\(runner.run.mode)")
        }
        return report
    }

    static func names(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
            .sorted()
    }

    /// The person's folder to copy into, made.
    static func chosenFolder(in workspace: Workspace) throws -> URL {
        let folder = workspace.url.appending(path: "Practice Mixes")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
