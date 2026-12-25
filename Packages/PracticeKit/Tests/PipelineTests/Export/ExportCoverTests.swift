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
        #expect(!made.coverLeftOut)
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

    /// A cover that isn't a picture at all, as a damaged one, is left out
    /// of the mixes, which play the same, and the export says so.
    @Test(arguments: [AudioFileFormat.mp3, .aac])
    func aCoverThatIsntAPictureIsLeftOutAndSaid(format: AudioFileFormat) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Fixture.song(withCover: Data("not a picture".utf8), in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(format), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.files.count == MixRecipe.all.count)
        #expect(try await Fixture.cover(in: made.files) == nil)
        #expect(made.coverLeftOut)
    }

    /// A song without a cover has nothing left out.
    @Test func aSongWithoutACoverHasNoneLeftOut() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try workspace.writeSong(named: "Harbor Road.wav")
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: file)
        let song = try #require(try workspace.listed().first)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.mp3), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.files.count == MixRecipe.all.count)
        #expect(!made.coverLeftOut)
    }

    /// A song whose mixes were made without its cover, which can't be
    /// read as a picture, is said at the end, as something to know: its
    /// mixes are made, so it isn't a song that failed, to export again.
    @Test func mixesMadeWithoutTheirSongsCoverAreSaid() async throws {
        // Arrange: the second of two songs' cover isn't a picture
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map {
            try Fixture.untracked($0, in: workspace)
        }
        let runner = ExportRunner(library: workspace.library) { song, _, _ in
            SongExporter.Made(
                files: [URL(filePath: "/mixes/1.flac"), URL(filePath: "/mixes/2.flac")],
                total: 2, coverLeftOut: song.name == "Night Drive")
        }
        runner.open()

        // Act
        try await runner.start(songs, options: Fixture.options(.flac)).value

        // Assert
        guard case .finished(let report, _) = runner.run.mode else {
            Issue.record("Not finished: \(runner.run.mode)")
            return
        }
        #expect(report.filesMade == 4)
        #expect(report.problems.isEmpty)
        #expect(
            report.notes == [
                "Night Drive's mixes have no cover art, as its cover can't be read as a "
                    + "picture. To add one, import a file of the song with cover art and "
                    + "choose Separate Again; its next export puts the cover in its mixes."
            ])
        #expect(!runner.run.offersExportAgain)
    }
}
