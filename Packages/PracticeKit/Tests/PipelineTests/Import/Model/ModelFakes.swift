import Audio
import CryptoKit
import Foundation
import Library
import Observation
import Pipeline
import PracticeVocabulary
import Separation
import Synchronization

/// A model of one small file, a test's stand-in for the 673 MB one.
enum TestModel {
    static let bytes = Data((0..<4_096).map { UInt8($0 % 251) })

    static let asset = ModelAsset(
        name: "test.aimodel", source: "https://example.invalid/test.aimodel",
        files: [
            .init(
                path: "main.bin", size: Int64(bytes.count),
                sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        ])

    /// A store for the model in `workspace`, downloading with `transport`.
    static func store(in workspace: Workspace, transport: ModelTransport) -> ModelStore {
        ModelStore(root: workspace.url.appending(path: "Models"), transport: transport)
    }

    /// Damages the model installed in `workspace`: its file keeps its
    /// size, so only its checksum can tell.
    static func damage(in workspace: Workspace) throws {
        try Data(bytes.reversed()).write(
            to: workspace.url.appending(path: "Models/\(asset.name)/main.bin"))
    }
}

/// Downloads the test model's file as `serving` says, counting each
/// download begun.
final class ModelTransport: DownloadTransport {
    /// How each download goes.
    enum Serving {
        /// The whole file comes.
        case file
        /// The connection fails.
        case failure
        /// Nothing comes until the download is cancelled.
        case holdUntilCancelled
        /// The first half comes, at once, then nothing more until the
        /// download is cancelled.
        case halfThenHold
    }

    private let serving: Serving
    private let begun = Mutex(0)
    private let started = AsyncStream<Void>.makeStream()

    init(_ serving: Serving) {
        self.serving = serving
    }

    /// How many downloads have begun.
    var downloads: Int { begun.withLock { $0 } }

    /// Returns once a download has begun.
    func untilStarted() async {
        for await _ in started.stream { return }
    }

    func download(
        _ url: URL, resumingAt offset: Int64, appendingTo destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        begun.withLock { $0 += 1 }
        started.continuation.yield()
        switch serving {
        case .file:
            try TestModel.bytes.dropFirst(Int(offset)).write(to: destination)
            progress(Int64(TestModel.bytes.count) - offset)
        case .failure:
            throw URLError(.notConnectedToInternet)
        case .holdUntilCancelled:
            try await Task.sleep(for: .seconds(3_600))
        case .halfThenHold:
            let half = TestModel.bytes.count / 2
            if offset < half {
                try TestModel.bytes.prefix(half).dropFirst(Int(offset)).write(to: destination)
                progress(Int64(half) - offset)
            }
            try await Task.sleep(for: .seconds(3_600))
        }
    }
}

/// Makes separators for a model, counting each load, and failing the
/// first `times` as `failure` says.
final class SeparatorLoads: Sendable {
    private let count = Mutex(0)
    private let failure: (any Error)?
    private let failures: Int

    init(failing failure: (any Error)? = nil, times failures: Int = .max) {
        self.failure = failure
        self.failures = failures
    }

    /// How many times the model was loaded.
    var loads: Int { count.withLock { $0 } }

    /// Loads the model at `folder`: a ``FakeSeparator``.
    @Sendable
    func load(_ folder: URL) async throws -> any StemSeparating {
        let load = count.withLock {
            $0 += 1
            return $0
        }
        if let failure, load <= failures { throw failure }
        return FakeSeparator()
    }
}

/// Loads the model only once the test lets it go, counting each load
/// begun, and failing then as `failure` says; a load stopped before then
/// throws, as the real one does.
final class HeldSeparatorLoads: Sendable {
    private let count = Mutex(0)
    private let goneAhead = Mutex(false)
    private let started = AsyncStream<Void>.makeStream()
    private let failure: (any Error)?

    init(failing failure: (any Error)? = nil) {
        self.failure = failure
    }

    /// How many times the model was loaded.
    var loads: Int { count.withLock { $0 } }

    /// Returns once a load has begun.
    func untilStarted() async {
        for await _ in started.stream { return }
    }

    /// Lets every load, held or to come, finish.
    func letGo() {
        goneAhead.withLock { $0 = true }
    }

    /// Loads the model at `folder`, once let go: a ``FakeSeparator``.
    @Sendable
    func load(_ folder: URL) async throws -> any StemSeparating {
        count.withLock { $0 += 1 }
        started.continuation.yield()
        while !goneAhead.withLock({ $0 }) {
            try await Task.sleep(for: .milliseconds(5))
        }
        if let failure { throw failure }
        return FakeSeparator()
    }
}

/// Separates as ``FakeSeparator`` does once the test lets it go, counting
/// the separations begun and the most running at once.
final class OverlapCountingSeparator: StemSeparating {
    private let counts = Mutex((begun: 0, running: 0, most: 0))
    private let goneAhead = Mutex(false)
    private let started = AsyncStream<Void>.makeStream()

    /// The most separations that ran at once.
    var mostAtOnce: Int { counts.withLock { $0.most } }

    /// How many separations have begun.
    var begun: Int { counts.withLock { $0.begun } }

    /// Returns once a separation has begun.
    func untilStarted() async {
        for await _ in started.stream { return }
    }

    /// Lets every separation, held or to come, finish.
    func letGo() {
        goneAhead.withLock { $0 = true }
    }

    func separate(
        _ audio: AudioSamples, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [Stem: AudioSamples] {
        counts.withLock {
            $0.begun += 1
            $0.running += 1
            $0.most = max($0.most, $0.running)
        }
        defer { counts.withLock { $0.running -= 1 } }
        started.continuation.yield()
        while !goneAhead.withLock({ $0 }) {
            try await Task.sleep(for: .milliseconds(5))
        }
        return try await FakeSeparator().separate(audio, progress: progress)
    }
}

/// Returns once `condition` holds, as observed: a test that waits on it
/// needs a time limit, as it waits for good if the condition never holds.
@MainActor
func until(_ condition: @escaping @MainActor () -> Bool) async {
    for await met in Observations({ condition() }) where met { return }
}

/// Every state a separation model is seen in, from now on, in order.
@MainActor
@Observable
final class StatesSeen {
    private(set) var seen: [SeparationModel.State] = []
    @ObservationIgnored private var watching: Task<Void, Never>?

    init(of model: SeparationModel) {
        watching = Task { [weak self] in
            for await state in Observations({ model.state }) { self?.seen.append(state) }
        }
    }

    deinit {
        watching?.cancel()
    }

    /// Returns once the state the model is in now has been seen.
    func untilFirst() async {
        await until { !self.seen.isEmpty }
    }
}
