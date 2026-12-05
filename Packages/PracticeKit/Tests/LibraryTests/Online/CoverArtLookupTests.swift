import Foundation
import Library
import Testing

struct CoverArtLookupTests {
    private static let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00])
    private let song = CoverArtLookup.Song(
        title: "Basket Case", artist: "Green Day", album: "Dookie", duration: 183)

    /// A small artwork address on Apple's image servers, named `name`.
    private static func art(_ name: String) -> String {
        "https://is1-ssl.mzstatic.com/image/thumb/\(name).jpg/100x100bb.jpg"
    }

    /// One track of a search answer, as JSON.
    private static func track(
        _ name: String, by artist: String = "Green Day", album: String = "Dookie",
        seconds: Double = 183, art: String
    ) -> String {
        #"{"trackName":"\#(name)","artistName":"\#(artist)","collectionName":"\#(album)","trackTimeMillis":\#(seconds * 1000),"artworkUrl100":"\#(art)"}"#
    }

    /// A lookup that answers the search with `tracks`, then `image`,
    /// keeping the image address it was asked for.
    private func lookup(
        _ tracks: [String], status: Int = 200, image: Data = jpeg, fetched: Fetched = Fetched()
    ) -> CoverArtLookup {
        CoverArtLookup(userAgent: "PracticeKit/1.0 (https://example.com)") { request in
            let isSearch = request.url?.host() == "itunes.apple.com"
            if !isSearch { fetched.url = request.url }
            let response = HTTPURLResponse(
                url: request.url ?? URL(filePath: "/"), statusCode: status, httpVersion: nil,
                headerFields: nil)
            let results = "[" + tracks.joined(separator: ",") + "]"
            let body = isSearch ? Data(#"{"resultCount":1,"results":\#(results)}"#.utf8) : image
            return (body, response ?? URLResponse())
        }
    }

    @Test func theSearchSendsOnlyTheArtistAndTitleAndNamesTheApp() throws {
        // Act
        let request = lookup([]).request(for: song)

        // Assert
        let parts = try #require(
            request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
        #expect(parts.host == "itunes.apple.com")
        #expect(parts.queryItems?.first { $0.name == "term" }?.value == "Green Day Basket Case")
        #expect(
            request.value(forHTTPHeaderField: "User-Agent")
                == "PracticeKit/1.0 (https://example.com)")
    }

    @Test func theAlbumTracksArtworkIsFetchedLarge() async throws {
        // Arrange: the demos come first in Apple's answer
        let fetched = Fetched()
        let tracks = [
            Self.track(
                "Basket Case (Cassette demo)", album: "Demos", seconds: 176, art: Self.art("demo")),
            Self.track("Basket Case", art: Self.art("dookie")),
            Self.track(
                "Basket Case (4-track demo)", album: "Demos", seconds: 188, art: Self.art("demo4")),
        ]

        // Act
        let data = try await lookup(tracks, fetched: fetched).artwork(for: song)

        // Assert
        #expect(data == Self.jpeg)
        #expect(
            fetched.url?.absoluteString
                == "https://is1-ssl.mzstatic.com/image/thumb/dookie.jpg/600x600bb.jpg")
    }

    @Test func aReissueMatchesWhenNothingCloserDoes() async throws {
        // Arrange
        let fetched = Fetched()
        let tracks = [Self.track("Basket Case (Remastered 2014)", art: Self.art("reissue"))]

        // Act
        _ = try await lookup(tracks, fetched: fetched).artwork(for: song)

        // Assert
        #expect(fetched.url?.absoluteString.contains("reissue") == true)
    }

    @Test(arguments: [("Basket Case", "Another Band"), ("Longview", "Green Day")])
    func anotherArtistOrSongIsNoMatch(title: String, artist: String) async throws {
        // Arrange
        let fetched = Fetched()
        let tracks = [Self.track(title, by: artist, art: Self.art("other"))]

        // Act
        let data = try await lookup(tracks, fetched: fetched).artwork(for: song)

        // Assert: nothing downloaded
        #expect(data == nil)
        #expect(fetched.url == nil)
    }

    @Test func namesMatchWhateverTheirCaseAccentsOrThe() async throws {
        // Arrange
        let asked = CoverArtLookup.Song(title: "Beyonce's Song!", artist: "Beatles")
        let tracks = [Self.track("beyoncé’s song", by: "The Beatles", art: Self.art("b"))]

        // Act & Assert
        #expect(try await lookup(tracks).artwork(for: asked) != nil)
    }

    @Test(arguments: [
        "https://evil.example.com/100x100bb.jpg",
        "https://mzstatic.com.evil.example/100x100bb.jpg",
        "http://is1.mzstatic.com/a/100x100bb.jpg",
    ])
    func artworkComesOnlyFromApplesImageServersOverHTTPS(art: String) async throws {
        // Arrange
        let fetched = Fetched()

        // Act
        let data = try await lookup([Self.track("Basket Case", art: art)], fetched: fetched)
            .artwork(for: song)

        // Assert
        #expect(data == nil)
        #expect(fetched.url == nil)
    }

    @Test func noMatchingTrackGivesNoArtwork() async throws {
        // Act & Assert
        #expect(try await lookup([]).artwork(for: song) == nil)
    }

    @Test func somethingThatIsntAnImageIsRefused() async {
        // Arrange
        let tracks = [Self.track("Basket Case", art: Self.art("dookie"))]

        // Act & Assert
        await #expect(throws: CoverArtLookup.Failure.unreadable(status: 200)) {
            try await lookup(tracks, image: Data("<html>".utf8)).artwork(for: song)
        }
    }

    @Test func aBusyAppleSaysSo() async {
        // Act & Assert
        await #expect(throws: CoverArtLookup.Failure.busy) {
            try await lookup([], status: 403).artwork(for: song)
        }
    }
}

/// The image address a stand-in fetch was asked for.
private final class Fetched: @unchecked Sendable {
    var url: URL?
}

struct CoverArtFileTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func foundArtworkIsSavedBesideTheSongUnderItsKind() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D])

        // Act
        try CoverArt.save(png, in: song.url)

        // Assert
        #expect(try Data(contentsOf: song.url.appending(path: "cover.png")) == png)
    }

    @Test func aSongWithNoArtworkFoundWaitsAMonthBeforeTheNextLookup() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }

        // Act
        let before = CoverArt.shouldLookUp(in: song.url, at: Self.noon)
        CoverArt.noteNotFound(in: song.url, at: Self.noon)

        // Assert
        #expect(before)
        #expect(!CoverArt.shouldLookUp(in: song.url, at: Self.noon.addingTimeInterval(86_400)))
        #expect(
            CoverArt.shouldLookUp(
                in: song.url, at: Self.noon.addingTimeInterval(CoverArt.retryAfter)))
    }

    @Test func savingArtworkClearsTheNote() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        CoverArt.noteNotFound(in: song.url, at: Self.noon)

        // Act
        try CoverArt.save(Data([0xFF, 0xD8, 0xFF]), in: song.url)

        // Assert
        #expect(CoverArt.shouldLookUp(in: song.url, at: Self.noon))
    }
}
