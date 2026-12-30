import Foundation
import Library
import PracticeVocabulary
import TestPictures
import Testing

struct CoverArtFinderTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// A library of: "Has Art" (cover.jpg), "No Artist" (no tags), "Found"
    /// (Apple has it) and "Missing" (Apple doesn't).
    private static func library() throws -> TemporaryFolder {
        let library = try TemporaryFolder()
        try library.writeSong(title: "No Artist")
        for title in ["Has Art", "Found", "Missing"] {
            let id = try library.writeSong(title: title, artist: "The Band")
            if title == "Has Art" {
                try library.write("x", at: "\(library.songPath(id))/cover.jpg")
            }
        }
        return library
    }

    /// A finder whose Apple knows only "Found", its cover `artwork`, a
    /// picture unless given, counting the searches.
    private static func finder(
        asked: Asked, status: Int = 200, artwork: Data? = nil
    ) throws -> CoverArtFinder {
        let jpeg = try artwork ?? TestPicture.make(as: .jpeg, width: 600, height: 600)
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
        let (asked, noted) = (Asked(), Noted())
        let songs = try library.songs()

        // Act
        let given = try await Self.finder(asked: asked).findMissing(
            in: songs, notFoundAt: [:], at: Self.noon, notFound: { noted.songs.append($0.id) })

        // Assert: the one Apple lacks is said to be not found
        #expect(asked.terms.sorted() == ["The Band Found", "The Band Missing"])
        #expect(given == 1)
        let again = try library.songs()
        #expect(again.first { $0.name == "Found" }?.coverArt?.url.lastPathComponent == "cover.jpg")
        #expect(again.first { $0.name == "Missing" }?.coverArt == nil)
        #expect(noted.songs == songs.filter { $0.name == "Missing" }.map(\.id))
    }

    @Test func aSongWithNothingFoundIsntAskedAgainSoon() async throws {
        // Arrange
        let library = try Self.library()
        defer { library.remove() }
        let (first, noted) = (Asked(), Noted())
        let songs = try library.songs()
        try await Self.finder(asked: first).findMissing(
            in: songs, notFoundAt: [:], at: Self.noon, notFound: { noted.songs.append($0.id) })
        let notFoundAt = Dictionary(uniqueKeysWithValues: noted.songs.map { ($0, Self.noon) })
        let second = Asked()

        // Act: the next day, with the library read again
        let now = try library.songs()
        try await Self.finder(asked: second).findMissing(
            in: now, notFoundAt: notFoundAt, at: Self.noon.addingTimeInterval(86_400))

        // Assert
        #expect(second.terms.isEmpty)
    }

    /// Artwork Apple has that isn't a picture is as good as none: the
    /// song waits a month, as one Apple has nothing for, rather than
    /// being asked again every visit.
    @Test func artworkThatIsntAPictureIsNoneFound() async throws {
        // Arrange
        let library = try Self.library()
        defer { library.remove() }
        let noted = Noted()
        let songs = try library.songs()
        // A JPEG's first bytes, and nothing of a picture after them
        let finder = try Self.finder(
            asked: Asked(), artwork: Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]))

        // Act
        let given = await finder.findMissing(
            in: songs, notFoundAt: [:], at: Self.noon, notFound: { noted.songs.append($0.id) })

        // Assert
        #expect(given == 0)
        #expect(
            Set(noted.songs)
                == Set(songs.filter { ["Found", "Missing"].contains($0.name) }.map(\.id)))
    }

    @Test func aBusyAppleStopsTheRound() async throws {
        // Arrange
        let library = try Self.library()
        defer { library.remove() }
        let (asked, noted) = (Asked(), Noted())
        let songs = try library.songs()

        // Act
        let given = try await Self.finder(asked: asked, status: 429).findMissing(
            in: songs, notFoundAt: [:], at: Self.noon, notFound: { noted.songs.append($0.id) })

        // Assert: asked once, then stopped, and nothing noted as missing
        #expect(asked.terms.count == 1)
        #expect(given == 0)
        #expect(noted.songs.isEmpty)
    }

    /// A cover a person chose for a song while the lookup asked about it
    /// stays: the cover found arrives after it, and is let go.
    @Test func aCoverChosenWhileTheLookupAskedIsKept() async throws {
        // Arrange: Apple's picture comes once the song has one chosen
        let library = try TemporaryFolder()
        defer { library.remove() }
        let song = try library.writeSong(title: "Found", artist: "The Band")
        let chosen = try TestPicture.make(as: .png, width: 300, height: 300)
        let chosenFile = library.url.appending(path: "\(library.songPath(song))/cover.png")
        let found = try TestPicture.make(as: .jpeg, width: 600, height: 600)
        let lookup = CoverArtLookup(userAgent: "PracticeKit test") { request in
            let isSearch = request.url?.host() == "itunes.apple.com"
            let art = "https://is1-ssl.mzstatic.com/a/100x100bb.jpg"
            let results =
                #"[{"trackName":"Found","artistName":"The Band","artworkUrl100":"\#(art)"}]"#
            if !isSearch { try chosen.write(to: chosenFile) }
            let response = HTTPURLResponse(
                url: request.url ?? URL(filePath: "/"), statusCode: 200, httpVersion: nil,
                headerFields: nil)
            return (
                isSearch ? Data(#"{"results":\#(results)}"#.utf8) : found, response ?? URLResponse()
            )
        }

        // Act
        let given = await CoverArtFinder(lookup: lookup, pause: .zero).findMissing(
            in: try library.songs(), notFoundAt: [:], at: Self.noon)

        // Assert: the chosen cover, alone
        #expect(given == 0)
        #expect(try Data(contentsOf: chosenFile) == chosen)
        let jpeg = library.url.appending(path: "\(library.songPath(song))/cover.jpg")
        #expect(!FileManager.default.fileExists(atPath: jpeg.path(percentEncoded: false)))
    }

    /// A cover found online is made again before it is kept, as a picture
    /// a person chooses is: nothing it carries beside the picture is kept.
    @Test(arguments: SecretInPicture.allCases)
    func aCoverFoundOnlineKeepsNothingBesideThePicture(hidden: SecretInPicture) async throws {
        // Arrange
        let library = try Self.library()
        defer { library.remove() }
        let finder = try Self.finder(asked: Asked(), artwork: try hidden.picture(side: 600))

        // Act
        await finder.findMissing(in: try library.songs(), notFoundAt: [:], at: Self.noon)

        // Assert
        let found = try #require(try library.songs().first { $0.name == "Found" }?.coverArt)
        #expect(!SecretInPicture.isKept(in: try Data(contentsOf: found.url)))
    }
}

/// The search terms a stand-in Apple was sent.
private final class Asked: @unchecked Sendable {
    var terms: [String] = []
}

/// The songs a stand-in finder said it found no artwork for.
private final class Noted: @unchecked Sendable {
    var songs: [SongID] = []
}
