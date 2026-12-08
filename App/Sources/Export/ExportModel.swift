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
        case exporting(song: String, done: Int, total: Int)
        case finished(files: Int, folder: URL?)
        case failed(String)
    }

    var isPresented = false
    var scope = Scope.song
    var format = AudioFileFormat.aac
    var makesSlowerCopies = true
    var matchesLoudness = true
    var replacesExisting = false
    private(set) var state = State.choosing
    private var work: Task<Void, Never>?
    private let library: LibraryLocation

    init(library: LibraryLocation) {
        self.library = library
    }

    /// Opens the sheet ready for a new export of the chosen song (the sheet
    /// switches to all songs when none is chosen).
    func present() {
        scope = .song
        state = .choosing
        isPresented = true
    }

    func start(selected: Song?, all songs: [Song]) {
        let targets = scope == .song ? [selected].compactMap { $0 } : songs.filter(\.isPlayable)
        let base = options()
        state = .exporting(song: targets.first?.name ?? "", done: 0, total: 0)
        work = Task {
            var made = 0
            for song in targets {
                var options = base
                // A song recorded down-tuned or with a capo exports in
                // standard tuning (transpose.txt is read once, into its tuning).
                let tuning: SongTuning
                do {
                    tuning = try SongTuning.resolve(
                        songFolder: song.folder, relativePath: song.relativePath,
                        libraryFolder: library.folder)
                } catch {
                    state = .failed(Self.describe(error, readingTuningOf: song))
                    return
                }
                options.transpose = Semitones(
                    Double((tuning.standardShift() ?? .none).semitones))
                let name = song.name
                do {
                    // The export's task holds the model until it ends, so its
                    // progress can too.
                    made += try await SongExporter(options: options).export(song) { done, total in
                        Task { @MainActor in self.show(name, done: done, total: total) }
                    }.count
                } catch is CancellationError {
                    break
                } catch SongExporter.Failure.mixesNotRead {
                    state = .failed(
                        "\(song.name)'s mixes folder couldn't be read, so its export stopped. "
                            + "Check that your library's drive is connected, then export again.")
                    return
                } catch {
                    state = .failed(
                        "\(song.name) could not be exported. Import it again, then export.")
                    return
                }
            }
            state = .finished(
                files: made,
                folder: targets.count == 1
                    ? targets.first?.folder.appending(path: "mixes") : library.folder)
        }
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

    /// What to say when `song`'s tuning couldn't be read for its export.
    static func describe(_ error: any Error, readingTuningOf song: Song) -> String {
        if case SongFile.Failure.damaged(let name) = error {
            return "\(song.name)'s tuning was damaged, so nothing was exported. The damaged file "
                + "is kept beside the song as \(name). Open the song to set its tuning, then "
                + "export again."
        }
        return "\(song.name)'s tuning couldn't be read, so nothing was exported. Check that "
            + "your library's drive is connected, then export again."
    }

    private func show(_ song: String, done: Int, total: Int) {
        guard case .exporting = state else { return }
        state = .exporting(song: song, done: done, total: total)
    }
}

extension ExportModel {
    /// The sheet's model already in `state`, for previews: its library is
    /// the sample songs' (``PreviewLibrary/folder``), and nothing is
    /// exported.
    static func preview(_ state: State = .choosing) -> ExportModel {
        let model = ExportModel(library: LibraryLocation(folder: PreviewLibrary.folder))
        model.state = state
        return model
    }
}
