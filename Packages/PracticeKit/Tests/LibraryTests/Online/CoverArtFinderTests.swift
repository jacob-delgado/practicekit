import Foundation
import Library
import Testing

struct CoverArtFinderTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00])

    /// A library of: "Has Art" (cover.jpg), "No Artist" (no tags), "Found"
    /// (Apple has it) and "Missing" (Apple doesn't).
    private static func library() throws -> TemporaryFolder {
        let library = try TemporaryFolder()
        try library.writeSong(title: "No Artist")
        for title in ["Has Art", "Found", "Missing"] {
            let id = try library.writeSong()
            try SongInfo(title: title, artist: "The Band").save(
                to: library.url.appending(path: "\(library.songPath(id))/info.json"))
            if title == "Has Art" {
                try library.write("x", at: "\(library.songPath(id))/cover.jpg")
            }
        }
        return library
    }

    /// A finder whose Apple knows only "Found", counting the searches.
    private static func finder(asked: Asked, status: Int = 200) -> CoverArtFinder {
        let lookup = CoverArtLookup(userAgent: "PracticeKit test") { request in
            let isSearch = request.url?.host() == "itunes.apple.com"
            let term =
                request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
                .queryItems?.first { $0.name == "term" }?.value ?? ""
            if isSearch { asked.terms.append(term) }
            let art = "https://is1-ssl.mzstatic.com/a/100x100bb.jpg"
            let results =
                term.hasSuffix("Found")
                ? #"[{"trackName":"Found","artistName":"The Band","artworkUrl100":"\#(art)"}]"#
                : "[]"
            let body = isSearch ? Data(#"{"results":\#(results)}"#.utf8) : jpeg
            let response = HTTPURLResponse(
                url: request.url ?? URL(filePath: "/"), statusCode: status, httpVersion: nil,
                headerFields: nil)
            return (body, response ?? URLResponse())
        }
        return CoverArtFinder(lookup: lookup, pause: .zero)
    }

    @Test func onlySongsWithoutArtworkButWithAnArtistAreLookedUp() async throws {
        // Arrange
        let library = try Self.library()
        defer { library.remove() }
        let asked = Asked()
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: library.url))

        // Act
        let given = await Self.finder(asked: asked).findMissing(in: songs, at: Self.noon)

        // Assert
        #expect(asked.terms.sorted() == ["The Band Found", "The Band Missing"])
        #expect(given == 1)
        let again = try LibraryScanner.songs(in: LibraryLocation(folder: library.url))
        #expect(again.first { $0.name == "Found" }?.coverArt?.lastPathComponent == "cover.jpg")
        #expect(again.first { $0.name == "Missing" }?.coverArt == nil)
    }

    @Test func aSongWithNothingFoundIsntAskedAgainSoon() async throws {
        // Arrange
        let library = try Self.library()
        defer { library.remove() }
        let first = Asked()
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: library.url))
        await Self.finder(asked: first).findMissing(in: songs, at: Self.noon)
        let second = Asked()

        // Act: the next day, with the library read again
        let now = try LibraryScanner.songs(in: LibraryLocation(folder: library.url))
        await Self.finder(asked: second).findMissing(
            in: now, at: Self.noon.addingTimeInterval(86_400))

        // Assert
        #expect(second.terms.isEmpty)
    }

    @Test func aBusyAppleStopsTheRound() async throws {
        // Arrange
        let library = try Self.library()
        defer { library.remove() }
        let asked = Asked()
        let songs = try LibraryScanner.songs(in: LibraryLocation(folder: library.url))

        // Act
        let given = await Self.finder(asked: asked, status: 429).findMissing(
            in: songs, at: Self.noon)

        // Assert: asked once, then stopped, and nothing noted as missing
        #expect(asked.terms.count == 1)
        #expect(given == 0)
        let again = Asked()
        await Self.finder(asked: again).findMissing(in: songs, at: Self.noon)
        #expect(again.terms.count == 2)
    }
}

/// The search terms a stand-in Apple was sent.
private final class Asked: @unchecked Sendable {
    var terms: [String] = []
}
