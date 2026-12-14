import Foundation

/// Fetches bytes over the network into a file. A seam so the model store can be
/// tested without the network.
public protocol DownloadTransport: Sendable {
    /// Appends the bytes of `url` from `offset` on to the file at
    /// `destination` (creating it if needed), reporting how many bytes this
    /// call has received so far, often enough while they come that a pause
    /// between reports means none came. If the server ignores `offset` and
    /// sends the whole file, the file is rewritten from the start.
    func download(
        _ url: URL, resumingAt offset: Int64, appendingTo destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws
}

/// Why a download failed.
public enum DownloadFailure: Error, Equatable {
    /// The server answered with a status other than 200 or 206.
    case httpStatus(Int)
}

/// Downloads with `URLSession`, resuming with an HTTP range request.
public struct URLSessionTransport: DownloadTransport {
    private let session: URLSession

    /// A transport using `session`.
    public init(session: URLSession = .shared) {
        self.session = session
    }

    /// Downloads `url` from `offset` with an HTTP range request.
    public func download(
        _ url: URL, resumingAt offset: Int64, appendingTo destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        var request = URLRequest(url: url)
        if offset > 0 { request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range") }
        let (bytes, response) = try await session.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 || status == 206 else { throw DownloadFailure.httpStatus(status) }
        let path = destination.path(percentEncoded: false)
        if status == 200 || !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: destination)
        do {
            try handle.seekToEnd()
            try await DownloadCopy { try handle.write(contentsOf: $0) }.run(
                bytes, progress: progress)
        } catch {
            do {
                try handle.close()
            } catch {
                // The copy's error, thrown below, is the one to report.
            }
            throw error
        }
        try handle.close()
    }
}

/// Writes a download's bytes as they come, a mebibyte at a time, saying
/// how many have come once a few have, then every half second or so
/// while they keep coming: a slow download is seen to move between
/// writes, so it isn't taken for one whose connection dropped, and a fast
/// one isn't said every few bytes.
public struct DownloadCopy {
    private static let chunk = 1 << 20
    /// How many bytes come between looks at the clock.
    private static let clockEvery: Int64 = 1 << 12
    /// The least time between reports.
    private static let reportEvery = Duration.milliseconds(500)
    private let write: (Data) throws -> Void
    private let now: () -> ContinuousClock.Instant

    /// A copy handing each run of bytes to `write`, the time read from
    /// `now`.
    public init(
        writing write: @escaping (Data) throws -> Void,
        now: @escaping () -> ContinuousClock.Instant = { .now }
    ) {
        self.write = write
        self.now = now
    }

    /// Writes `bytes`, telling `progress` how many have come in all.
    public func run<Bytes: AsyncSequence<UInt8, any Error>>(
        _ bytes: Bytes, progress: (Int64) -> Void
    ) async throws {
        var buffer = Data()
        buffer.reserveCapacity(Self.chunk)
        var received: Int64 = 0
        var reported: ContinuousClock.Instant?
        for try await byte in bytes {
            buffer.append(byte)
            received += 1
            if buffer.count >= Self.chunk {
                try write(buffer)
                buffer.removeAll(keepingCapacity: true)
            }
            guard received.isMultiple(of: Self.clockEvery) else { continue }
            let instant = now()
            if let reported, instant - reported < Self.reportEvery { continue }
            reported = instant
            progress(received)
        }
        if !buffer.isEmpty { try write(buffer) }
        progress(received)
    }
}
