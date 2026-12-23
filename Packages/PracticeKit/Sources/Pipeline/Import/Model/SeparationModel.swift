import Accessibility
import Audio
import Foundation
import Library
import Observation
import PracticeVocabulary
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
        /// Not downloaded, or deleted as damaged.
        case missing
        /// Downloading: this fraction of it, 0 to 1, has come.
        case downloading(Double)
        /// Paused by the person when this fraction had come, which is
        /// kept: the download carries on from there.
        case paused(Double)
        /// Installed and checked, in this folder.
        case ready(URL)
        /// Installed in this folder, but it wouldn't load: its files are
        /// being checked, and no song begins on it meanwhile.
        case verifying(URL)
        /// Installed and whole in this folder, but it wouldn't start:
        /// short of memory, most likely. No song begins on it until the
        /// person tries it again, so the songs waiting don't each fail.
        case wontStart(URL)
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
            case .downloading, .ready, .verifying, .wontStart, .noFolder: false
            }
        }

        /// Whether the separator comes for the songs waiting for it: here,
        /// or on its way. Its download put off, paused or failed, or the
        /// model not starting, they only wait.
        public var isComing: Bool {
            switch self {
            case .checking, .downloading, .ready, .verifying: true
            case .missing, .paused, .wontStart, .downloadFailed, .noFolder: false
            }
        }

        /// A download began: from the start, or from where it was paused.
        func downloadBegan() -> State {
            if case .paused(let fraction) = self { .downloading(fraction) } else { .downloading(0) }
        }

        /// The look on disk ended, finding the model in `folder`, or none.
        /// A download begun meanwhile goes on: its own end decides. One
        /// paused, or failed, stays so, unless the model is found.
        func looked(finding folder: URL?) -> State {
            switch self {
            case .downloading, .verifying, .wontStart: self
            case .paused, .downloadFailed: folder.map(State.ready) ?? self
            case .checking, .missing, .ready, .noFolder: folder.map(State.ready) ?? .missing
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

        /// The model would not load: its files are checked, and it isn't
        /// ready meanwhile.
        func loadFailed() -> State {
            if case .ready(let folder) = self { .verifying(folder) } else { self }
        }

        /// The check after a failed load ended: a whole model is said not
        /// to start; a damaged one is deleted, to be downloaded again.
        func verified(intact: Bool) -> State {
            guard case .verifying(let folder) = self else { return self }
            return intact ? .wontStart(folder) : .missing
        }

        /// The person tries a model that wouldn't start again: it is
        /// ready, and loads again for the next song.
        func triedAgain() -> State {
            if case .wontStart(let folder) = self { .ready(folder) } else { self }
        }
    }

    /// Whose separation runs, one at a time for the whole app, and the
    /// imports waiting their turn, first come, first served: two at once
    /// would hold the model's working memory twice, and Core AI running
    /// one separator twice at once isn't known to be safe. A turn covers
    /// loading the model too, so it loads once.
    enum Turns {
        /// None separates.
        case free
        /// One separates; these wait, in order.
        case taken(waiting: [Waiter])

        /// An import waiting its turn: whose, and how to wake it.
        struct Waiter {
            let id: UUID
            let importer: UUID
            let turnCame: CheckedContinuation<Void, any Error>
        }

        /// `waiter` joins the line behind the turn taken; with none
        /// taken, it has the turn, and is to be woken at once.
        func joined(by waiter: Waiter) -> (turns: Turns, hasTurn: Bool) {
            guard case .taken(let waiting) = self else { return (.taken(waiting: []), true) }
            return (.taken(waiting: waiting + [waiter]), false)
        }

        /// The separation running ended: the first waiting has the turn,
        /// or none does.
        func passed() -> (turns: Turns, next: Waiter?) {
            guard case .taken(var waiting) = self, !waiting.isEmpty else { return (.free, nil) }
            let next = waiting.removeFirst()
            return (.taken(waiting: waiting), next)
        }

        /// The import waiting as `id` was stopped: it leaves the line.
        func left(by id: UUID) -> (turns: Turns, leaving: Waiter?) {
            guard case .taken(var waiting) = self,
                let index = waiting.firstIndex(where: { $0.id == id })
            else { return (self, nil) }
            let leaving = waiting.remove(at: index)
            return (.taken(waiting: waiting), leaving)
        }

        /// Whether `importer` waits its turn.
        func isWaiting(_ importer: UUID) -> Bool {
            guard case .taken(let waiting) = self else { return false }
            return waiting.contains { $0.importer == importer }
        }
    }

    /// Where the model is now.
    public private(set) var state: State = .checking
    private let store: ModelStore?
    private let asset: ModelAsset
    private let makeSeparator: @Sendable (URL) async throws -> any StemSeparating
    private let announce: @MainActor (String) -> Void
    private var separator: (any StemSeparating)?
    private var turns = Turns.free
    /// The folder whose model was checked and found whole this launch,
    /// as it wouldn't start: not read again, all 673 MB, as it fails
    /// again.
    private var foundWhole: URL?
    /// The download running, if one is.
    private var downloading: Task<URL, any Error>?
    /// How fast the download running has come, for the time it has left.
    private var pace = DownloadPace()

    /// The model `asset`, kept in `store` (nil when there is no folder to
    /// keep it in), loaded by `makeSeparator`, and what VoiceOver is told
    /// (`announce`).
    public init(
        store: ModelStore? = SeparationModel.standardStore(), asset: ModelAsset = .htdemucsFT,
        makeSeparator: @escaping @Sendable (URL) async throws -> any StemSeparating = {
            try await StemSeparator(model: $0)
        },
        announce: @escaping @MainActor (String) -> Void = {
            AccessibilityNotification.Announcement($0).post()
        }
    ) {
        self.store = store
        self.asset = asset
        self.makeSeparator = makeSeparator
        self.announce = announce
    }

    /// A model that looks for nothing and downloads nothing, shown in
    /// `state`: a preview's.
    public convenience init(showing state: State) {
        self.init(store: nil)
        self.state = state
    }

    /// What the box says when the model won't start, and VoiceOver as it
    /// appears.
    public static let wontStartSentence =
        "The instrument separator couldn't start, which can happen when the Mac is short of memory. Quit apps you aren't using, then try again."

    /// How many bytes the download is.
    public var downloadBytes: Int64 { asset.totalSize }

    /// The download size, for the consent question.
    public var downloadSize: String {
        downloadBytes.formatted(.fileSize)
    }

    /// What the download running is said to have left at `now`: about
    /// how long, once its pace is steady, or waiting for the connection
    /// while nothing comes; nil before, and while none runs.
    public func downloadEstimate(at now: ContinuousClock.Instant) -> DownloadPace.Estimate? {
        guard case .downloading = state else { return nil }
        return pace.estimate(of: downloadBytes, at: now)
    }

    /// Whether the model is installed and checked.
    public var isReady: Bool {
        if case .ready = state { true } else { false }
    }

    /// Looks on disk for the model, once, as the app starts: a window
    /// opening after changes nothing, as the model is every window's.
    /// What happened during the look (a download begun or failed) stands.
    public func lookOnDisk() async {
        guard let store else {
            state = .noFolder
            return
        }
        guard state == .checking else { return }
        let found = await store.installedURL(for: asset)
        state = state.looked(finding: found)
    }

    /// Downloads and verifies the model, unless it is here or downloading
    /// already: from the start, or from where it was paused.
    public func download() async {
        guard let store, state.canBeginDownload else { return }
        state = state.downloadBegan()
        pace = DownloadPace()
        // From the start, so a download nothing comes to says it waits.
        if case .downloading(let fraction) = state { notePace(fraction) }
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

    /// Tries the model again after it wouldn't start, as the person asks
    /// once they have quit apps: the songs waiting begin.
    public func tryAgain() {
        state = state.triedAgain()
    }

    /// Separates `audio` for `importer`'s import, reporting progress from 0
    /// to 1, once no other import is separating: one at a time for the
    /// whole app, in turn. The model loads the first time. Stopped while it
    /// waits, it leaves the line at once.
    public func separate(
        _ audio: AudioSamples, for importer: UUID,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        try await takeTurn(for: importer)
        defer { passTurn() }
        let separator = try await loadedSeparator()
        return try await separator.separate(audio, progress: progress)
    }

    /// Whether `importer`'s import waits for another to finish separating.
    public func isWaiting(_ importer: UUID) -> Bool {
        turns.isWaiting(importer)
    }

    /// Returns once `importer` has the turn: at once if none separates,
    /// else as the imports before it finish.
    private func takeTurn(for importer: UUID) async throws {
        guard case .taken = turns else {
            turns = .taken(waiting: [])
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { turnCame in
                joinLine(Turns.Waiter(id: id, importer: importer, turnCame: turnCame))
            }
        } onCancel: {
            // Called where the import was stopped; the line is the main actor's.
            Task { @MainActor in self.leaveLine(id) }
        }
    }

    /// Puts `waiter` in line for the turn, unless its import was stopped
    /// already.
    private func joinLine(_ waiter: Turns.Waiter) {
        guard !Task.isCancelled else {
            waiter.turnCame.resume(throwing: CancellationError())
            return
        }
        let (turns, hasTurn) = turns.joined(by: waiter)
        self.turns = turns
        if hasTurn { waiter.turnCame.resume() }
    }

    /// Gives the turn to the first import waiting, if one is.
    private func passTurn() {
        let (turns, next) = turns.passed()
        self.turns = turns
        next?.turnCame.resume()
    }

    /// Takes the import waiting as `id`, stopped, out of the line.
    private func leaveLine(_ id: UUID) {
        let (turns, leaving) = turns.left(by: id)
        self.turns = turns
        leaving?.turnCame.resume(throwing: CancellationError())
    }

    /// The loaded separator, loading the model the first time. A model
    /// that won't load is deleted if it is damaged, so the songs after
    /// wait for it to be downloaded again; one whole is kept, and said
    /// not to start, so every song waits for Try Again, the one that met
    /// it too. A load stopped, as Stop is pressed, isn't the model's fault
    /// and leaves it ready.
    private func loadedSeparator() async throws -> any StemSeparating {
        if let separator { return separator }
        guard case .ready(let folder) = state else { throw Failure.notReady }
        do {
            let loaded = try await makeSeparator(folder)
            separator = loaded
            return loaded
        } catch StemSeparator.Failure.modelUnavailable {
            guard await deleteIfDamaged() else { throw Failure.notReady }
            throw StemSeparator.Failure.modelUnavailable
        }
    }

    /// Deletes the model, which would not load, so it is downloaded
    /// again, if its files fail the store's check: damaged, or gone. One
    /// whose files check out is kept, as a download would bring the same
    /// bytes; found whole once, its files are only looked for after, not
    /// read again. It isn't ready while it is checked, or removed, so no
    /// song begins on it. Kept, its box appears, and VoiceOver is told
    /// once, not for each song that then meets it: the person may be on
    /// another screen, playing. Returns whether it was deleted.
    private func deleteIfDamaged() async -> Bool {
        guard let store, case .ready(let folder) = state else { return false }
        state = state.loadFailed()
        let intact: Bool
        if foundWhole == folder, await store.installedURL(for: asset) == folder {
            intact = true
        } else {
            intact = await store.isIntact(asset)
        }
        if intact { foundWhole = folder }
        state = state.verified(intact: intact)
        guard !intact else {
            announce(Self.wontStartSentence)
            return false
        }
        do {
            try await store.remove(asset)
        } catch {
            // Its marker went first, so it isn't found installed: the
            // download fetches it again, and replaces what is left.
        }
        return true
    }

    /// The standard model store, or nil when there is no Application
    /// Support folder, which ``lookOnDisk()`` says.
    public static func standardStore() -> ModelStore? {
        do {
            return try ModelStore.standard()
        } catch {
            return nil
        }
    }

    private func showDownload(_ fraction: Double) {
        state = state.downloadCame(to: fraction)
        notePace(fraction)
    }

    private func notePace(_ fraction: Double) {
        pace.note(Int64(fraction * Double(downloadBytes)), at: .now)
    }
}

extension SeparationModel {
    /// Why the model couldn't separate, other than being damaged.
    public enum Failure: Error, Equatable, Sendable {
        /// It isn't ready: it wouldn't start, its files checked out, as
        /// when the Mac is short of memory, so it waits for Try Again; or
        /// it stopped being ready as the import waited its turn, another
        /// window's song finding it damaged. The import waits for it
        /// again, the model's box saying why.
        case notReady
    }

    /// How a download ended.
    enum DownloadEnding {
        case installed(URL)
        case paused
        case failed
    }
}

/// Hands an import the model's separator only as its song reaches
/// separation, so the model loads on first use, and in its turn
/// (``SeparationModel/separate(_:for:progress:)``).
struct LoadOnFirstUseSeparator: StemSeparating {
    private let model: SeparationModel
    private let importer: UUID

    /// A separator separating with `model` for `importer`'s imports.
    init(model: SeparationModel, importer: UUID) {
        self.model = model
        self.importer = importer
    }

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        try await model.separate(audio, for: importer, progress: progress)
    }
}

extension SeparationModel {
    /// How many bytes of the download are still to come: all of them
    /// until it begins, or after it failed, the rest while it runs or is
    /// paused, none once it is in, or when there is no folder for it.
    public var downloadStillToCome: Int64 {
        switch state {
        case .missing, .downloadFailed: downloadBytes
        case .downloading(let done), .paused(let done): Int64(Double(downloadBytes) * (1 - done))
        case .checking, .ready, .verifying, .wontStart, .noFolder: 0
        }
    }

    /// The folder the model is kept in; nil when there is none.
    public var folder: URL? { store?.folder }
}
