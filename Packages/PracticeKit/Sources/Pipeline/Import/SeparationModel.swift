import Audio
import Foundation
import Library
import Observation
import Separation

/// The separation model: whether it is installed, downloading it once the
/// person agrees, and loading it for imports. Its modes are ``State``'s,
/// moved only by the transitions declared there.
@MainActor
@Observable
public final class SeparationModel {
    /// Where the model is.
    public enum State: Equatable, Sendable {
        /// Being looked for on disk.
        case checking
        /// Not downloaded, or put aside as damaged.
        case missing
        /// Downloading: this fraction of it, 0 to 1, has come.
        case downloading(Double)
        /// Paused by the person when this fraction had come, which is
        /// kept: the download carries on from there.
        case paused(Double)
        /// Installed and checked, in this folder.
        case ready(URL)
        /// The download failed: the connection, most likely.
        case downloadFailed
        /// There is no Application Support folder to keep it in, so nothing
        /// can be downloaded until PracticeKit opens again.
        case noFolder

        /// Whether a download can begin: the model is neither here nor
        /// coming, and there is a folder to keep it in.
        var canBeginDownload: Bool {
            switch self {
            case .checking, .missing, .paused, .downloadFailed: true
            case .downloading, .ready, .noFolder: false
            }
        }

        /// A download began: from the start, or from where it was paused.
        func downloadBegan() -> State {
            if case .paused(let fraction) = self { .downloading(fraction) } else { .downloading(0) }
        }

        /// The look on disk ended, finding the model in `folder`, or none.
        /// A download begun meanwhile goes on: its own end decides. One
        /// paused stays paused, unless the model is found.
        func looked(finding folder: URL?) -> State {
            switch self {
            case .downloading: self
            case .paused: folder.map(State.ready) ?? self
            case .checking, .missing, .ready, .downloadFailed, .noFolder:
                folder.map(State.ready) ?? .missing
            }
        }

        /// `fraction` of the download has come.
        func downloadCame(to fraction: Double) -> State {
            if case .downloading = self { .downloading(fraction) } else { self }
        }

        /// The download ended: installed in `folder`, paused, or failed.
        func downloadEnded(_ ending: DownloadEnding) -> State {
            switch ending {
            case .installed(let folder): .ready(folder)
            case .paused:
                if case .downloading(let fraction) = self { .paused(fraction) } else { .missing }
            case .failed: .downloadFailed
            }
        }

        /// The model would not load, and was put aside.
        func putAside() -> State {
            if case .ready = self { .missing } else { self }
        }
    }

    /// How a download ended.
    enum DownloadEnding {
        case installed(URL)
        case paused
        case failed
    }

    /// Where the model is now.
    public private(set) var state: State = .checking
    private let store: ModelStore?
    private let asset: ModelAsset
    private let makeSeparator: @Sendable (URL) async throws -> any StemSeparating
    private var separator: (any StemSeparating)?
    /// The download running, if one is.
    private var downloading: Task<URL, any Error>?

    /// The model `asset`, kept in `store` (nil when there is no folder to
    /// keep it in), loaded by `makeSeparator`.
    public init(
        store: ModelStore? = SeparationModel.standardStore(), asset: ModelAsset = .htdemucsFT,
        makeSeparator: @escaping @Sendable (URL) async throws -> any StemSeparating = {
            try await StemSeparator(model: $0)
        }
    ) {
        self.store = store
        self.asset = asset
        self.makeSeparator = makeSeparator
    }

    /// A model that looks for nothing and downloads nothing, shown in
    /// `state`: a preview's.
    public convenience init(showing state: State) {
        self.init(store: nil)
        self.state = state
    }

    /// How many bytes the download is.
    public var downloadBytes: Int64 { asset.totalSize }

    /// The download size, for the consent question.
    public var downloadSize: String {
        downloadBytes.formatted(.byteCount(style: .file))
    }

    /// Whether the model is installed and checked.
    public var isReady: Bool {
        if case .ready = state { true } else { false }
    }

    /// Finds out whether the model is installed.
    public func refresh() async {
        guard let store else {
            state = .noFolder
            return
        }
        state = state.looked(finding: await store.installedURL(for: asset))
    }

    /// Downloads and verifies the model, unless it is here or downloading
    /// already: from the start, or from where it was paused.
    public func download() async {
        guard let store, state.canBeginDownload else { return }
        state = state.downloadBegan()
        let asset = asset
        let work = Task {
            try await store.install(asset) { fraction in
                Task { @MainActor in self.showDownload(fraction) }
            }
        }
        downloading = work
        defer { downloading = nil }
        do {
            state = state.downloadEnded(.installed(try await work.value))
        } catch {
            state = state.downloadEnded(work.isCancelled ? .paused : .failed)
        }
    }

    /// Pauses the download. What came is kept, so the next download
    /// carries on from there.
    public func pauseDownload() {
        downloading?.cancel()
    }

    /// The loaded separator, loading the model the first time. A model
    /// that won't load is put aside, so the songs after wait for it to be
    /// downloaded again; a load stopped, as Stop is pressed, isn't the
    /// model's fault and leaves it ready.
    public func loadedSeparator() async throws -> any StemSeparating {
        if let separator { return separator }
        guard case .ready(let folder) = state else { throw StemSeparator.Failure.modelUnavailable }
        do {
            let loaded = try await makeSeparator(folder)
            separator = loaded
            return loaded
        } catch StemSeparator.Failure.modelUnavailable {
            await putAside(folder)
            throw StemSeparator.Failure.modelUnavailable
        }
    }

    /// Deletes the model in `folder`, which would not load, so it is
    /// downloaded again: unless it was put aside, or downloaded again,
    /// while it loaded.
    private func putAside(_ folder: URL) async {
        guard state == .ready(folder) else { return }
        separator = nil
        do {
            try await store?.remove(asset)
        } catch {
            // A model that cannot be removed is downloaded over.
        }
        state = state.putAside()
    }

    /// The standard model store, or nil when there is no Application
    /// Support folder, which ``refresh()`` says.
    public static func standardStore() -> ModelStore? {
        do {
            return try ModelStore.standard()
        } catch {
            return nil
        }
    }

    private func showDownload(_ fraction: Double) {
        state = state.downloadCame(to: fraction)
    }
}

/// Hands the importer the separator only when a song reaches separation, so
/// the model loads once, on first use.
public struct LoadOnFirstUseSeparator: StemSeparating {
    private let model: SeparationModel

    /// A separator loading `model` as a song first reaches separation.
    public init(model: SeparationModel) {
        self.model = model
    }

    /// Separates `audio` with the model, loading it first if it isn't.
    public func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        let separator = try await model.loadedSeparator()
        return try await separator.separate(audio, progress: progress)
    }
}
