import Foundation

/// Fetches bytes over the network into a file. A seam so the model store can be
/// tested without the network.
public protocol DownloadTransport: Sendable {
    /// Appends the bytes of `url` from `offset` on to the file at
    /// `destination` (creating it if needed), reporting how many bytes this
    /// call has written so far. If the server ignores `offset` and sends the
    /// whole file, the file is rewritten from the start.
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
    private static let chunk = 1 << 20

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
            try await Self.copy(bytes, to: handle, progress: progress)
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

    private static func copy(
        _ bytes: URLSession.AsyncBytes, to handle: FileHandle,
        progress: @Sendable (Int64) -> Void
    ) async throws {
        var buffer = Data()
        buffer.reserveCapacity(chunk)
        var written: Int64 = 0
        for try await byte in bytes {
            buffer.append(byte)
            if buffer.count >= chunk {
                try handle.write(contentsOf: buffer)
                written += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                progress(written)
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            written += Int64(buffer.count)
            progress(written)
        }
    }
}
