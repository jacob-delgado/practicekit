import CryptoKit
import Foundation
import Separation
import Synchronization
import Testing

/// Serves files from memory, honoring the resume offset, and records each
/// request.
final class FakeTransport: DownloadTransport {
    private let files: [URL: Data]
    private let log = Mutex<[(url: URL, offset: Int64)]>([])

    init(files: [URL: Data]) {
        self.files = files
    }

    var requests: [(url: URL, offset: Int64)] { log.withLock { $0 } }

    func download(
        _ url: URL, resumingAt offset: Int64, appendingTo destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        log.withLock { $0.append((url, offset)) }
        let body = (files[url] ?? Data()).dropFirst(Int(offset))
        let path = destination.path(percentEncoded: false)
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: destination)
        try handle.seekToEnd()
        try handle.write(contentsOf: body)
        try handle.close()
        progress(Int64(body.count))
    }
}

/// Serves as ``FakeTransport`` does, but the person cancels the install
/// during its first download: the bytes written by then still land, as a
/// real download's do.
final class CancelledTransport: DownloadTransport {
    let served: FakeTransport

    init(serving served: FakeTransport) {
        self.served = served
    }

    func download(
        _ url: URL, resumingAt offset: Int64, appendingTo destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        withUnsafeCurrentTask { $0?.cancel() }
        try await served.download(
            url, resumingAt: offset, appendingTo: destination, progress: progress)
    }
}

struct ModelStoreTests {
    private static let weights = Data((0..<10_000).map { UInt8($0 % 251) })
    private static let metadata = Data(#"{"name":"test"}"#.utf8)

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func asset(weightsChecksum: String = sha256(weights)) -> ModelAsset {
        ModelAsset(
            name: "test.aimodel", source: "https://example.com/models/test.aimodel",
            files: [
                .init(path: "metadata.json", size: Int64(metadata.count), sha256: sha256(metadata)),
                .init(path: "main.mlirb", size: Int64(weights.count), sha256: weightsChecksum),
            ])
    }

    private static func transport(for asset: ModelAsset) throws -> FakeTransport {
        FakeTransport(files: [
            try asset.url(for: asset.files[0]): metadata,
            try asset.url(for: asset.files[1]): weights,
        ])
    }

    private static func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "ModelStoreTests-\(UUID().uuidString)")
    }

    @Test func installDownloadsVerifiesAndReportsCompletion() async throws {
        // Arrange
        let root = Self.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let asset = Self.asset()
        let store = ModelStore(root: root, transport: try Self.transport(for: asset))
        let last = Mutex(0.0)

        // Act
        let folder = try await store.install(asset) { value in last.withLock { $0 = value } }

        // Assert
        #expect(try Data(contentsOf: folder.appending(path: "main.mlirb")) == Self.weights)
        #expect(await store.installedURL(for: asset) == folder)
        #expect(last.withLock { $0 } == 1)
    }

    @Test func anInstalledModelIsNotDownloadedAgain() async throws {
        // Arrange
        let root = Self.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let asset = Self.asset()
        let transport = try Self.transport(for: asset)
        let store = ModelStore(root: root, transport: transport)
        _ = try await store.install(asset)

        // Act
        _ = try await store.install(asset)

        // Assert
        #expect(transport.requests.count == asset.files.count)
    }

    @Test(arguments: [false, true])
    func anInstalledModelIsIntactUntilAFileChanges(changed: Bool) async throws {
        // Arrange: installed, then maybe a byte changed, its size kept
        let root = Self.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let asset = Self.asset()
        let store = ModelStore(root: root, transport: try Self.transport(for: asset))
        let folder = try await store.install(asset)
        if changed {
            try Data(Self.weights.reversed()).write(to: folder.appending(path: "main.mlirb"))
        }

        // Act
        let intact = await store.isIntact(asset)

        // Assert
        #expect(intact == !changed)
    }

    @Test func aPartialDownloadResumesWhereItStopped() async throws {
        // Arrange
        let root = Self.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let asset = Self.asset()
        let staging = root.appending(path: ".staging/test.aimodel")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Self.weights.prefix(4_000).write(to: staging.appending(path: "main.mlirb"))
        let transport = try Self.transport(for: asset)
        let store = ModelStore(root: root, transport: transport)

        // Act
        let folder = try await store.install(asset)

        // Assert
        #expect(transport.requests.last?.offset == 4_000)
        #expect(try Data(contentsOf: folder.appending(path: "main.mlirb")) == Self.weights)
    }

    @Test func aCancelledInstallStopsAndInstallsNothing() async throws {
        // Arrange
        let root = Self.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let asset = Self.asset()
        let transport = try Self.transport(for: asset)
        let store = ModelStore(root: root, transport: CancelledTransport(serving: transport))

        // Act
        let result = await Task { try await store.install(asset) }.result

        // Assert: the second file is never asked for
        #expect(throws: CancellationError.self) { try result.get() }
        #expect(await store.installedURL(for: asset) == nil)
        #expect(transport.requests.count == 1)
    }

    @Test func aChecksumMismatchFailsAndInstallsNothing() async throws {
        // Arrange
        let root = Self.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let asset = Self.asset(weightsChecksum: String(repeating: "0", count: 64))
        let store = ModelStore(root: root, transport: try Self.transport(for: asset))

        // Act & Assert
        await #expect(throws: ModelStore.Failure.checksumMismatch(file: "main.mlirb")) {
            try await store.install(asset)
        }
        #expect(await store.installedURL(for: asset) == nil)
    }

    @Test func removeDeletesTheInstalledModel() async throws {
        // Arrange
        let root = Self.makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let asset = Self.asset()
        let store = ModelStore(root: root, transport: try Self.transport(for: asset))
        _ = try await store.install(asset)

        // Act
        try await store.remove(asset)

        // Assert
        #expect(await store.installedURL(for: asset) == nil)
    }

    @Test func aModelThatCantAllBeRemovedIsNoLongerInstalled() async throws {
        // Arrange: its files locked, so it can't all be deleted
        let root = Self.makeRoot()
        let asset = Self.asset()
        let store = ModelStore(root: root, transport: try Self.transport(for: asset))
        let folder = try await store.install(asset)
        let locked = folder.appending(path: "main.mlirb")
        let lockedToo = folder.appending(path: "metadata.json")
        try Self.lock(locked, true)
        try Self.lock(lockedToo, true)
        defer {
            try? Self.lock(locked, false)
            try? Self.lock(lockedToo, false)
            try? FileManager.default.removeItem(at: root)
        }

        // Act
        await #expect(throws: (any Error).self) { try await store.remove(asset) }

        // Assert: to be downloaded again, not found installed as it was
        #expect(await store.installedURL(for: asset) == nil)
    }

    /// Locks `file`, as Finder's Get Info does, so it can't be deleted;
    /// or unlocks it.
    private static func lock(_ file: URL, _ locked: Bool) throws {
        try FileManager.default.setAttributes(
            [.immutable: locked], ofItemAtPath: file.path(percentEncoded: false))
    }

    @Test func thePinnedSeparationModelIsAbout673Megabytes() {
        // Arrange
        let asset = ModelAsset.htdemucsFT

        // Act
        let megabytes = asset.totalSize / 1_000_000

        // Assert
        #expect(megabytes == 672)
    }
}
