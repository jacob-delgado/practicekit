import Audio
import CoreGraphics
import Foundation
import ImageIO
import Library
import Pipeline
import PracticeVocabulary
import Testing
import UniformTypeIdentifiers

/// A song's cover art in its mixes' tags: JPEG, PNG or GIF, the pictures
/// an MP3's tag takes, a cover of another format converted, and one that
/// can't be read as a picture left out and said so.
@MainActor
struct ExportCoverTests {
    /// The side of the synthesized covers, in pixels.
    private static let side = 48

    /// A cover `side` pixels square, as a picture of `type`; with
    /// transparency, its left half clear.
    private static func picture(as type: UTType, transparent: Bool = false) throws -> Data {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let alpha: CGImageAlphaInfo = transparent ? .premultipliedLast : .noneSkipLast
        let context = try #require(
            CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: alpha.rawValue))
        context.setFillColor(red: 0.8, green: 0.3, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: transparent ? side / 2 : 0, y: 0, width: side, height: side))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// The song imported into `workspace`'s library, its cover `cover`,
    /// saved as the library saves one.
    private static func song(withCover cover: Data, in workspace: Workspace) async throws -> Song {
        let file = try workspace.writeSong(named: "Harbor Road.wav")
        let folder = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: file).folder
        try cover.write(to: folder.appending(path: CoverArt.fileName(for: cover)))
        return try #require(try workspace.listed().first)
    }

    /// A song titled `name` with a folder of its own in `workspace`'s
    /// library, and no stems: what a fake export needs.
    private static func untracked(_ name: String, in workspace: Workspace) throws -> Song {
        let id = SongID()
        let folder = SongFolder.folder(of: id, in: workspace.library)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return Song.untracked(id, in: folder, titled: name)
    }

    /// The cover in the tags of `song`'s guitar-only mix among `files`.
    private static func cover(in files: [URL]) async throws -> Data? {
        let guitar = try #require(
            files.first { $0.lastPathComponent.hasPrefix("Harbor Road - guitar only") })
        return await SongTags.read(from: guitar).artwork
    }

    /// The type and pixel width of `picture`, as ImageIO reads it.
    private static func read(_ picture: Data) -> (type: String?, width: Int?) {
        guard let source = CGImageSourceCreateWithData(picture as CFData, nil) else {
            return (nil, nil)
        }
        let width = CGImageSourceCreateImageAtIndex(source, 0, nil)?.width
        return (CGImageSourceGetType(source) as String?, width)
    }

    private static func options(_ format: AudioFileFormat) -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = format
        options.slowerSpeeds = []
        return options
    }

    /// LAME takes only JPEG, PNG and GIF, and refuses the rest: a cover
    /// saved as HEIC or TIFF goes into the mix as JPEG, the same picture.
    @Test(arguments: [UTType.heic, .tiff], [AudioFileFormat.mp3, .aac])
    func aCoverOfAnotherFormatGoesInAsJPEG(type: UTType, format: AudioFileFormat) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.song(withCover: try Self.picture(as: type), in: workspace)

        // Act
        let made = try await SongExporter(
            options: Self.options(format), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        let cover = try #require(try await Self.cover(in: made.files))
        #expect(Self.read(cover) == (UTType.jpeg.identifier, Self.side))
        #expect(!made.coverLeftOut)
    }

    /// JPEG can't keep transparency, so a cover with it goes in as PNG.
    @Test func aCoverWithTransparencyGoesInAsPNG() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let tiff = try Self.picture(as: .tiff, transparent: true)
        let song = try await Self.song(withCover: tiff, in: workspace)

        // Act
        let made = try await SongExporter(
            options: Self.options(.mp3), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        let cover = try #require(try await Self.cover(in: made.files))
        #expect(Self.read(cover) == (UTType.png.identifier, Self.side))
    }

    /// A cover that isn't a picture at all, as a damaged one, is left out
    /// of the mixes, which play the same, and the export says so.
    @Test(arguments: [AudioFileFormat.mp3, .aac])
    func aCoverThatIsntAPictureIsLeftOutAndSaid(format: AudioFileFormat) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.song(withCover: Data("not a picture".utf8), in: workspace)

        // Act
        let made = try await SongExporter(
            options: Self.options(format), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.files.count == MixRecipe.all.count)
        #expect(try await Self.cover(in: made.files) == nil)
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
            options: Self.options(.mp3), trashItem: workspace.trash.trash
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
            try Self.untracked($0, in: workspace)
        }
        let runner = ExportRunner(library: workspace.library) { song, _, _ in
            SongExporter.Made(
                files: [URL(filePath: "/mixes/1.flac"), URL(filePath: "/mixes/2.flac")],
                total: 2, coverLeftOut: song.name == "Night Drive")
        }
        runner.open()

        // Act
        try await runner.start(songs, options: Self.options(.flac)).value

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
