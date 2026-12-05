import Foundation
import Library
import Testing

struct LyricsLookupTests {
    private let song = LyricsLookup.Song(
        title: "I Want to Live", artist: "Borislav Slavov", album: "Soundtrack", duration: 232.6)

    /// A lookup that answers every request with `status` and `body`, and
    /// keeps the request it was sent.
    private func lookup(
        status: Int, body: String, headers: [String: String] = [:], sent: Sent = Sent()
    ) -> LyricsLookup {
        LyricsLookup(userAgent: "PracticeKit/1.0 (https://example.com)") { request in
            sent.request = request
            let response = HTTPURLResponse(
                url: request.url ?? URL(filePath: "/"), statusCode: status, httpVersion: nil,
                headerFields: headers)
            return (Data(body.utf8), response ?? URLResponse())
        }
    }

    @Test func theRequestSendsOnlyTheSongAndNamesTheApp() throws {
        // Act
        let request = lookup(status: 404, body: "").request(for: song)

        // Assert
        let parts = try #require(
            request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
        #expect(parts.host == "lrclib.net")
        #expect(parts.path == "/api/get")
        #expect(
            parts.queryItems == [
                .init(name: "track_name", value: "I Want to Live"),
                .init(name: "artist_name", value: "Borislav Slavov"),
                .init(name: "album_name", value: "Soundtrack"),
                .init(name: "duration", value: "233"),
            ])
        #expect(
            request.value(forHTTPHeaderField: "User-Agent")
                == "PracticeKit/1.0 (https://example.com)")
    }

    @Test func timedLyricsArePreferred() async throws {
        // Arrange
        let body =
            #"{"instrumental":false,"plainLyrics":"Plain","syncedLyrics":"[00:17.12] I feel"}"#

        // Act
        let lyrics = try await lookup(status: 200, body: body).lyrics(for: song)

        // Assert
        #expect(lyrics?.lines == [.init(time: 17.12, text: "I feel")])
    }

    @Test func plainLyricsAreUsedWhenNoneAreTimed() async throws {
        // Arrange
        let body = #"{"instrumental":false,"plainLyrics":"One\nTwo","syncedLyrics":null}"#

        // Act
        let lyrics = try await lookup(status: 200, body: body).lyrics(for: song)

        // Assert
        #expect(lyrics?.lines.map(\.text) == ["One", "Two"])
        #expect(lyrics?.isTimed == false)
    }

    @Test(arguments: [
        (404, #"{"name":"TrackNotFound"}"#),
        (200, #"{"instrumental":true,"plainLyrics":null,"syncedLyrics":null}"#),
    ])
    func noLyricsForAMissingOrInstrumentalSong(status: Int, body: String) async throws {
        // Act & Assert
        #expect(try await lookup(status: status, body: body).lyrics(for: song) == nil)
    }

    @Test func aBusyServerSaysWhenToTryAgain() async {
        // Arrange
        let busy = lookup(status: 429, body: "", headers: ["Retry-After": "30"])

        // Act & Assert
        await #expect(throws: LyricsLookup.Failure.busy(retryAfter: 30)) {
            try await busy.lyrics(for: song)
        }
    }

    @Test func anUnreadableAnswerIsAnError() async {
        // Act & Assert
        await #expect(throws: LyricsLookup.Failure.unreadable(status: 200)) {
            try await lookup(status: 200, body: "<html>").lyrics(for: song)
        }
    }
}

/// The last request a stand-in fetch was sent.
private final class Sent: @unchecked Sendable {
    var request: URLRequest?
}
