import Foundation
import Separation
import Synchronization
import Testing

/// Answers requests from memory, honoring Range unless told to ignore it,
/// the way a CDN might.
final class StubProtocol: URLProtocol {
    struct Reply: Sendable {
        let status: Int
        let body: Data
        let ignoresRange: Bool
    }

    static let replies = Mutex<[URL: Reply]>([:])

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let reply = Self.replies.withLock({ $0[url] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
            return
        }
        var status = reply.status
        var body = reply.body
        if let range = request.value(forHTTPHeaderField: "Range"), !reply.ignoresRange,
            status == 200,
            let offset = Int(range.dropFirst("bytes=".count).dropLast())
        {
            status = 206
            body = body.dropFirst(offset)
        }
        let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)
        if let response {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite(.serialized)
struct URLSessionTransportTests {
    private static let body = Data((0..<5_000).map { UInt8($0 % 251) })

    private static func transport() -> URLSessionTransport {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return URLSessionTransport(session: URLSession(configuration: configuration))
    }

    private static func serve(_ url: URL, status: Int = 200, ignoresRange: Bool = false) {
        StubProtocol.replies.withLock {
            $0[url] = StubProtocol.Reply(status: status, body: body, ignoresRange: ignoresRange)
        }
    }

    private static func file() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "TransportTests-\(UUID().uuidString)")
    }

    @Test func aWholeFileIsDownloaded() async throws {
        // Arrange
        let url = try #require(URL(string: "https://example.test/whole"))
        Self.serve(url)
        let destination = Self.file()
        defer { try? FileManager.default.removeItem(at: destination) }

        // Act
        try await Self.transport().download(url, resumingAt: 0, appendingTo: destination) { _ in }

        // Assert
        #expect(try Data(contentsOf: destination) == Self.body)
    }

    @Test func aPartialFileIsResumedFromWhereItStopped() async throws {
        // Arrange
        let url = try #require(URL(string: "https://example.test/resume"))
        Self.serve(url)
        let destination = Self.file()
        defer { try? FileManager.default.removeItem(at: destination) }
        try Self.body.prefix(1_200).write(to: destination)

        // Act
        try await Self.transport().download(url, resumingAt: 1_200, appendingTo: destination) { _ in
        }

        // Assert
        #expect(try Data(contentsOf: destination) == Self.body)
    }

    @Test func aServerThatIgnoresTheResumeStartsTheFileOver() async throws {
        // Arrange
        let url = try #require(URL(string: "https://example.test/ignores"))
        Self.serve(url, ignoresRange: true)
        let destination = Self.file()
        defer { try? FileManager.default.removeItem(at: destination) }
        try Data(repeating: 0xFF, count: 1_200).write(to: destination)

        // Act
        try await Self.transport().download(url, resumingAt: 1_200, appendingTo: destination) { _ in
        }

        // Assert: the stale bytes are gone, not kept in front
        #expect(try Data(contentsOf: destination) == Self.body)
    }

    @Test func anErrorStatusIsReported() async throws {
        // Arrange
        let url = try #require(URL(string: "https://example.test/missing"))
        Self.serve(url, status: 404)
        let destination = Self.file()
        defer { try? FileManager.default.removeItem(at: destination) }

        // Act & Assert
        await #expect(throws: DownloadFailure.httpStatus(404)) {
            try await Self.transport().download(url, resumingAt: 0, appendingTo: destination) { _ in
            }
        }
    }
}
