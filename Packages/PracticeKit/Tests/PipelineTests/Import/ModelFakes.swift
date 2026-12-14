import CryptoKit
import Foundation
import Observation
import Pipeline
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

/// Returns once `condition` holds, as observed: a test that waits on it
/// needs a time limit, as it waits for good if the condition never holds.
@MainActor
func until(_ condition: @escaping @MainActor () -> Bool) async {
    for await met in Observations({ condition() }) where met { return }
}
