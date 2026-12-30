import Foundation
import ImageIO
import Library
import Pipeline
import PracticeVocabulary
import TestPictures
import Testing

/// A song file's artwork is made again before the library keeps it as the
/// song's cover, as Choose Artwork… keeps a picture, never copied: a
/// cover goes in every mix shared with others, and a file can carry what
/// no tag says. Artwork that isn't a picture is no cover.
@MainActor
struct SongFileCoverTests {
    private let workspace: Workspace
    private let importer: SongImporter

    init() throws {
        workspace = try Workspace()
        importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
    }

    /// An M4A of Harbor Road, named `name`, carrying `artwork`.
    private func song(named name: String = "Harbor Road.m4a", artwork: Data) async throws -> URL {
        try await workspace.writeTaggedSong(
            named: name, title: "Harbor Road", artist: "The Tide", artwork: artwork)
    }

    /// The listed song's cover, as kept.
    private func keptCover() throws -> Data {
        try Data(contentsOf: try #require(try workspace.listed().first?.coverArt?.url))
    }

    /// Whether `cover` is a picture ImageIO reads whole.
    private static func isAPicture(_ cover: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(cover as CFData, nil) else { return false }
        return CGImageSourceGetStatus(source) == .statusComplete
            && CGImageSourceCreateImageAtIndex(source, 0, nil) != nil
    }

    @Test(arguments: SecretInPicture.allCases)
    func aNewSongsCoverKeepsNothingBesideThePicture(hidden: SecretInPicture) async throws {
        // Arrange
        defer { workspace.remove() }
        let file = try await song(artwork: hidden.picture())
        try #require(SecretInPicture.isKept(in: try #require(await SongTags.artwork(of: file))))

        // Act
        _ = try await importer.importSong(from: file)

        // Assert
        let cover = try keptCover()
        #expect(!SecretInPicture.isKept(in: cover))
        #expect(Self.isAPicture(cover))
    }

    @Test(arguments: SecretInPicture.allCases)
    func aSongSeparatedAgainKeepsNothingOfItsNewCoverBesideThePicture(
        hidden: SecretInPicture
    ) async throws {
        // Arrange: Harbor Road, then a copy of it with artwork
        defer { workspace.remove() }
        _ = try await importer.importSong(from: try workspace.writeSong(named: "Harbor Road.wav"))
        let copy = try await song(named: "Harbor Road (copy).m4a", artwork: hidden.picture())

        // Act
        _ = try await importer.importSong(from: copy)

        // Assert
        let cover = try keptCover()
        #expect(!SecretInPicture.isKept(in: cover))
        #expect(Self.isAPicture(cover))
    }

    @Test(arguments: SecretInPicture.allCases)
    func artworkSavedAgainKeepsNothingBesideThePicture(hidden: SecretInPicture) async throws {
        // Arrange: Harbor Road, with no cover, and a file of it with one
        defer { workspace.remove() }
        let saved = try await importer.importSong(
            from: try workspace.writeSong(named: "Harbor Road.wav"))
        let song = try #require(SongID(folderName: saved.folder.lastPathComponent))
        let file = try await self.song(artwork: hidden.picture())

        // Act
        try await importer.saveArtworkAgain(from: file, toSong: song)

        // Assert
        let cover = try keptCover()
        #expect(!SecretInPicture.isKept(in: cover))
        #expect(Self.isAPicture(cover))
    }

    /// A song file's artwork that isn't a picture is no cover: the song
    /// imports without one, as from a file with no artwork.
    @Test func artworkThatIsntAPictureGivesTheSongNoCover() async throws {
        // Arrange
        defer { workspace.remove() }
        let file = try await song(artwork: Data("not a picture".utf8))

        // Act
        _ = try await importer.importSong(from: file)

        // Assert
        let listed = try #require(try workspace.listed().first)
        #expect(listed.coverArt == nil)
    }

    /// Saving such artwork again says the file has none to save.
    @Test func artworkThatIsntAPictureIsNoneToSaveAgain() async throws {
        // Arrange
        defer { workspace.remove() }
        let saved = try await importer.importSong(
            from: try workspace.writeSong(named: "Harbor Road.wav"))
        let song = try #require(SongID(folderName: saved.folder.lastPathComponent))
        let file = try await self.song(artwork: Data("not a picture".utf8))

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.noArtwork) {
            try await importer.saveArtworkAgain(from: file, toSong: song)
        }
    }
}
