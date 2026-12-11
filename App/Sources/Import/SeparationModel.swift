import Audio
import Foundation
import Library
import Observation
import Pipeline
import Separation

/// The separation model: whether it is installed, downloading it once the
/// person agrees, and loading it for imports.
@MainActor
@Observable
final class SeparationModel {
    enum State: Equatable {
        case checking
        case missing
        case downloading(Double)
        case ready(URL)
        case failed(String)
        /// There is no Application Support folder to keep it in, so nothing
        /// can be downloaded until PracticeKit opens again.
        case noFolder
    }

    private(set) var state: State = .checking
    private let store: ModelStore?
    private let asset: ModelAsset
    private let makeSeparator: @Sendable (URL) async throws -> any StemSeparating
    private var separator: (any StemSeparating)?
    /// The download running, if one is.
    private var downloading: Task<URL, any Error>?

    init(
        store: ModelStore? = SeparationModel.standardStore(), asset: ModelAsset = .htdemucsFT,
        makeSeparator: @escaping @Sendable (URL) async throws -> any StemSeparating = {
            try await StemSeparator(model: $0)
        }
    ) {
        self.store = store
        self.asset = asset
        self.makeSeparator = makeSeparator
    }

    /// The download size, for the consent question.
    var downloadSize: String {
        asset.totalSize.formatted(.byteCount(style: .file))
    }

    var isReady: Bool {
        if case .ready = state { true } else { false }
    }

    /// Finds out whether the model is installed.
    func refresh() async {
        guard let store else {
            state = .noFolder
            return
        }
        state = await store.installedURL(for: asset).map(State.ready) ?? .missing
    }

    /// Downloads and verifies the model, unless it is downloading already.
    /// A download cancelled leaves it missing, as it was.
    func download() async {
        guard let store, downloading == nil else { return }
        state = .downloading(0)
        let asset = asset
        let work = Task {
            try await store.install(asset) { fraction in
                Task { @MainActor in self.showDownload(fraction) }
            }
        }
        downloading = work
        defer { downloading = nil }
        do {
            state = .ready(try await work.value)
        } catch {
            state =
                work.isCancelled
                ? .missing
                : .failed(
                    "The separation model couldn't be downloaded. Check your internet connection, then try again."
                )
        }
    }

    /// Stops the download. What came is kept, so the next download
    /// carries on from there.
    func cancelDownload() {
        downloading?.cancel()
    }

    /// The loaded separator, loading the model the first time.
    func loadedSeparator() async throws -> any StemSeparating {
        if let separator { return separator }
        guard case .ready(let folder) = state else { throw StemSeparator.Failure.modelUnavailable }
        let loaded = try await makeSeparator(folder)
        separator = loaded
        return loaded
    }

    /// Forgets a model that would not load, so the next import downloads it
    /// again.
    func discardDamagedModel() async {
        separator = nil
        do {
            try await store?.remove(asset)
        } catch {
            // A model that cannot be removed is downloaded over.
        }
        state = .missing
    }

    /// The standard model store, or nil when there is no Application
    /// Support folder, which ``refresh()`` says.
    static func standardStore() -> ModelStore? {
        do {
            return try ModelStore.standard()
        } catch {
            return nil
        }
    }

    private func showDownload(_ fraction: Double) {
        if case .downloading = state { state = .downloading(fraction) }
    }
}

/// Hands the importer the separator only when a song reaches separation, so
/// the model loads once, on first use.
struct LoadOnFirstUseSeparator: StemSeparating {
    let model: SeparationModel

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        let separator = try await model.loadedSeparator()
        return try await separator.separate(audio, progress: progress)
    }
}

extension SeparationModel {
    /// The separation model in `state`, for previews: it has no store, so
    /// nothing is looked for or downloaded.
    static func preview(_ state: State) -> SeparationModel {
        let model = SeparationModel(store: nil)
        model.state = state
        return model
    }
}
