import Audio
import Foundation
import Library
import Pipeline
import Testing
import UniformTypeIdentifiers

/// A song's cover art in its mixes' tags: JPEG, PNG or GIF, the pictures
/// an MP3's tag takes, a cover of another format converted, and one that
/// can't be read as a picture left out and said so.
@MainActor
struct ExportCoverTests {
    private typealias Fixture = CoverFixture

    /// LAME takes only JPEG, PNG and GIF, and refuses the rest: a cover
    /// saved as HEIC or TIFF goes into the mix as JPEG, the same picture.
    @Test(arguments: [UTType.heic, .tiff], [AudioFileFormat.mp3, .aac])
    func aCoverOfAnotherFormatGoesInAsJPEG(type: UTType, format: AudioFileFormat) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Fixture.song(withCover: try Fixture.picture(as: type), in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(format), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        let cover = try #require(try await Fixture.cover(in: made.files))
        #expect(Fixture.read(cover) == (UTType.jpeg.identifier, Fixture.side))
        #expect(made.coverLeftOut == nil)
    }

    /// JPEG can't keep transparency, so a cover with it goes in as PNG.
    @Test func aCoverWithTransparencyGoesInAsPNG() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let tiff = try Fixture.picture(as: .tiff, transparent: true)
        let song = try await Fixture.song(withCover: tiff, in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.mp3), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        let cover = try #require(try await Fixture.cover(in: made.files))
        #expect(Fixture.read(cover) == (UTType.png.identifier, Fixture.side))
    }

    /// A cover stored on its side, to be turned as it shows, as a portrait
    /// photo from an iPhone is, goes in turned: a player that ignores how
    /// a tag's picture is stored shows it upright.
    @Test(arguments: [UTType.heic, .tiff])
    func aCoverStoredOnItsSideGoesInUpright(type: UTType) async throws {
        // Arrange: 64 wide, 32 high, stored to be turned a quarter (6)
        let workspace = try Workspace()
        defer { workspace.remove() }
        let sideways = try Fixture.picture(as: type, width: 64, height: 32, orientation: 6)
        let song = try await Fixture.song(withCover: sideways, in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.mp3), trashItem: workspace.trash.trash
        ).export(song)

        // Assert: as it shows, and its pixels so
        let cover = try #require(try await Fixture.cover(in: made.files))
        #expect(try Fixture.shownSize(of: cover) == (32, 64))
        #expect(Fixture.read(cover) == (UTType.jpeg.identifier, 32))
    }

    /// A converted cover larger than any player shows is made smaller, to
    /// 1400 pixels on its longest side, as each of a song's mixes carries
    /// its own copy.
    @Test func aLargeCoverGoesInNoLargerThanAPlayerShows() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let large = try Fixture.picture(as: .tiff, width: 2800, height: 2100)
        let song = try await Fixture.song(withCover: large, in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.aac), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        let cover = try #require(try await Fixture.cover(in: made.files))
        #expect(try Fixture.shownSize(of: cover) == (1400, 1050))
    }
}
