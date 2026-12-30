import Audio
import Foundation
import Library
import Pipeline
import Testing
import UniformTypeIdentifiers

/// A song's cover art in its mixes' tags: made again from its picture as
/// JPEG, or PNG where it is partly clear, the pictures an MP3's tag takes,
/// whatever it was saved as.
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

    /// A cover a library kept as it came, as a song file's artwork was
    /// kept before this version, goes in each mix made again from its
    /// picture: nothing else of it reaches whoever the mix is shared
    /// with.
    @Test(arguments: SecretInPicture.allCases)
    func aMixCarriesNothingOfItsCoverBesideThePicture(hidden: SecretInPicture) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Fixture.song(withCover: try hidden.picture(), in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.aac), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        let cover = try #require(try await Fixture.cover(in: made.files))
        #expect(!SecretInPicture.isKept(in: cover))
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

    /// Mixes made before a song's artwork changed keep the artwork they
    /// were made with, and the sheet says how to put the new one on them;
    /// mixes made after it say nothing.
    @Test(arguments: [(-3_600.0, true), (3_600.0, false)])
    func mixesMadeBeforeTheArtworkChangedAreSaid(
        mixesAge: TimeInterval, isSaid: Bool
    ) async throws {
        // Arrange: 2 mixes made an hour before or after the cover
        let workspace = try Workspace()
        defer { workspace.remove() }
        let made = try ExportFixtures.song("Harbor Road", in: workspace, mixesMade: 2)
        let mixes = made.folder.appending(path: "mixes")
        let cover = made.folder.appending(path: "cover.jpg")
        try Fixture.picture(as: .jpeg).write(to: cover)
        let coverWritten = Date.now
        for name in try FileManager.default.contentsOfDirectory(
            atPath: mixes.path(percentEncoded: false))
        {
            try FileManager.default.setAttributes(
                [.modificationDate: coverWritten.addingTimeInterval(mixesAge)],
                ofItemAtPath: mixes.appending(path: name).path(percentEncoded: false))
        }
        let song = Song(
            id: made.id, folder: made.folder, stems: nil, facts: made.facts,
            coverArt: CoverArtFile(url: cover, written: coverWritten))

        // Act
        let plan = await SongExporter.plan(.chosen(song), options: SongExporter.Options())

        // Assert
        let said =
            "Harbor Road's artwork changed after its mixes were made. Turn on “Replace mixes "
            + "already made” to put it on them."
        #expect(plan.notices(tunerAt: 440).contains(said) == isSaid)
    }
}
