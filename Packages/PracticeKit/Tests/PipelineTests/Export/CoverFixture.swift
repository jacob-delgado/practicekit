import Audio
import CoreGraphics
import Foundation
import ImageIO
import Library
import Pipeline
import PracticeVocabulary
import Testing
import UniformTypeIdentifiers

/// Covers synthesized for the export's cover tests, the songs that have
/// them, and how a mix's cover is read back.
@MainActor
enum CoverFixture {
    /// The side of the synthesized covers, in pixels.
    static let side = 48

    /// A cover `width` by `height` pixels, `side` square unless given, as
    /// a picture of `type`; with transparency, its left half clear; with
    /// an `orientation` (EXIF's 1 to 8), stored to be turned as it shows.
    static func picture(
        as type: UTType, width: Int = side, height: Int = side, transparent: Bool = false,
        orientation: Int? = nil
    ) throws -> Data {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let alpha: CGImageAlphaInfo = transparent ? .premultipliedLast : .noneSkipLast
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: alpha.rawValue))
        context.setFillColor(red: 0.8, green: 0.3, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: transparent ? width / 2 : 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        let properties = orientation.map { [kCGImagePropertyOrientation: $0] as CFDictionary }
        CGImageDestinationAddImage(destination, image, properties)
        try #require(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// The width and height of `picture` as it shows, turned by any
    /// orientation it is stored with.
    static func shownSize(of picture: Data) throws -> (width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithData(picture as CFData, nil))
        let properties = try #require(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        let turned = [5, 6, 7, 8].contains(properties[kCGImagePropertyOrientation] as? Int ?? 1)
        return turned ? (height, width) : (width, height)
    }

    /// The song imported into `workspace`'s library, its cover `cover`,
    /// saved as the library saves one. A quarter second long: a cover goes
    /// in however long a mix plays, and every moment more is rendered
    /// again for each of the song's mixes.
    static func song(withCover cover: Data, in workspace: Workspace) async throws -> Song {
        let file = try workspace.writeSong(named: "Harbor Road.wav", seconds: 0.25)
        let folder = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: file).folder
        try cover.write(to: folder.appending(path: CoverArt.fileName(for: cover)))
        return try #require(try workspace.listed().first)
    }

    /// A song titled `name` with a folder of its own in `workspace`'s
    /// library, and no stems: what a fake export needs.
    static func untracked(_ name: String, in workspace: Workspace) throws -> Song {
        let id = SongID()
        let folder = SongFolder.folder(of: id, in: workspace.library)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return Song.untracked(id, in: folder, titled: name)
    }

    /// The cover in the tags of `song`'s guitar-only mix among `files`.
    static func cover(in files: [URL]) async throws -> Data? {
        let guitar = try #require(
            files.first { $0.lastPathComponent.hasPrefix("Harbor Road - guitar only") })
        return await SongTags.read(from: guitar).artwork
    }

    /// The type and pixel width of `picture`, as ImageIO reads it.
    static func read(_ picture: Data) -> (type: String?, width: Int?) {
        guard let source = CGImageSourceCreateWithData(picture as CFData, nil) else {
            return (nil, nil)
        }
        let width = CGImageSourceCreateImageAtIndex(source, 0, nil)?.width
        return (CGImageSourceGetType(source) as String?, width)
    }

    static func options(_ format: AudioFileFormat) -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = format
        options.slowerSpeeds = []
        return options
    }
}
