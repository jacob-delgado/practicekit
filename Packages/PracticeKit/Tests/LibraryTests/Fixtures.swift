import Audio
import CoreGraphics
import Foundation
import ImageIO
import Library
import PracticeVocabulary
import Synchronization
import Testing
import UniformTypeIdentifiers

/// A throwaway folder for one test, removed when the test's `defer` runs,
/// and what the journal would know of the songs written in it.
final class TemporaryFolder: Sendable {
    let url: URL
    /// The songs written, as the journal would know them.
    private let known = Mutex<[SongID: SongFacts]>([:])

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "LibraryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// Writes `contents` at a path relative to the folder, creating parents.
    @discardableResult
    func write(_ contents: String = "", at relativePath: String) throws -> URL {
        let file = url.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
        return file
    }

    /// Writes empty files for the four stems with the given extension in
    /// the folder at `stemsPath`.
    func writeStems(in stemsPath: String, fileExtension: String) throws {
        for stem in ["drums", "bass", "other", "vocals"] {
            try write(at: "\(stemsPath)/\(stem).\(fileExtension)")
        }
    }

    /// Writes the four stems in the folder at `stemsPath` as import does,
    /// a fifth of a second of silence in FLAC each (Core Audio leaves a
    /// FLAC of one packet unmarked), tagged as stored at `storedGain`, or
    /// untagged when nil, as before PracticeKit kept it with them.
    func writeTracks(in stemsPath: String, storedGain: Decibels?) throws {
        let folder = url.appending(path: stemsPath)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let silence = [Float](repeating: 0, count: 8_820)
        for stem in Stem.allCases {
            let file = folder.appending(path: "\(stem.rawValue).flac")
            try AudioFile.write(
                AudioSamples(channels: [silence, silence], sampleRate: 44_100), to: file,
                as: .flac)
            if let storedGain { try StemFiles.tag(file, storedAt: storedGain) }
        }
    }

    /// A song's folder in the library, `Songs/<id>`, relative to the folder.
    func songPath(_ id: SongID) -> String {
        "Songs/\(id.folderName)"
    }

    /// Writes a song as the library keeps it: `Songs/<id>/`, with its four
    /// stems (``writeTracks(in:storedGain:)``) in a `stems-<uuid>` folder
    /// unless `stems` is false, tagged as stored at `storedGain`, and notes
    /// what the journal would know of it: `title`, its `artist` and those
    /// stems.
    @discardableResult
    func writeSong(
        _ id: SongID = SongID(), title: String = "Song", artist: String? = nil,
        stems: Bool = true, storedGain: Decibels? = Decibels(0), tempo: SongTempo = SongTempo()
    ) throws -> SongID {
        try FileManager.default.createDirectory(
            at: url.appending(path: songPath(id)), withIntermediateDirectories: true)
        let stemsID = UUID()
        if stems {
            try writeTracks(
                in: "\(songPath(id))/stems-\(stemsID.uuidString)", storedGain: storedGain)
        }
        known.withLock {
            $0[id] = SongFacts(
                title: title, artist: artist, album: nil, recordingSeconds: 180,
                recordingTuningSemitones: nil, stemsID: stemsID, tempo: tempo)
        }
        return id
    }

    /// What the journal would know of the songs written.
    var facts: [SongID: SongFacts] { known.withLock { $0 } }

    /// The library in the folder.
    var library: LibraryLocation { LibraryLocation(folder: url) }

    /// The library's songs, as a window lists them: its folders, joined
    /// to what the journal would know.
    func songs() throws -> [Song] {
        try LibraryScanner.scan(in: library).songs(knowing: facts)
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Pictures synthesized for the cover tests: one of a color, and one
/// carrying what ImageIO reads no tag of, as a phone's photo might.
enum TestPicture {
    /// A picture `width` by `height` pixels of one color, as `type`; with
    /// transparency, its left half clear; with an `orientation` (EXIF's 1
    /// to 8), stored to be turned as it shows.
    static func make(
        as type: UTType, width: Int, height: Int, transparent: Bool = false,
        orientation: Int? = nil, properties: [CFString: Any] = [:]
    ) throws -> Data {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let alpha: CGImageAlphaInfo = transparent ? .premultipliedLast : .noneSkipLast
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: alpha.rawValue))
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: transparent ? width / 2 : 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(
            CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        var stored = properties
        if let orientation { stored[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, image, stored as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A black PNG `side` pixels square, a bit a pixel, made byte by
    /// byte, as no drawing context makes one so large in so little
    /// memory: a picture made to exhaust memory as it's read.
    static func black(side: Int) throws -> Data {
        let rows = Data(count: (1 + (side + 7) / 8) * side)
        var stream = Data([0x78, 0x01])
        stream.append(try (rows as NSData).compressed(using: .zlib) as Data)
        // Adler-32 of zeros: its sum stays 1, its sum of sums counts them.
        stream.append(bigEndian: UInt32(rows.count % 65_521) << 16 | 1)
        var header = Data()
        header.append(bigEndian: UInt32(side))
        header.append(bigEndian: UInt32(side))
        header.append(contentsOf: [1, 0, 0, 0, 0])
        var png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        png.appendChunk("IHDR", header)
        png.appendChunk("IDAT", stream)
        png.appendChunk("IEND", Data())
        return png
    }

    /// What a picture can carry that ImageIO reads no tag of.
    enum Hidden: CaseIterable, Sendable {
        /// A place in its GPS tags, and a JPEG comment segment.
        case placeAndComment
        /// A JPEG comment segment alone.
        case comment
        /// Bytes after a JPEG's end.
        case afterTheEnd
        /// A PNG text chunk.
        case textChunk
    }

    /// What a picture carries that no tag says, as a phone's photo might.
    static let secret = Data("Harbor Road, 37.33 N 122.03 W".utf8)

    /// A small upright square picture, the cover's own size, carrying
    /// ``secret`` as `hidden` says.
    static func hiding(_ hidden: Hidden) throws -> Data {
        switch hidden {
        case .placeAndComment:
            let place: [CFString: Any] = [
                kCGImagePropertyGPSDictionary: [
                    kCGImagePropertyGPSLatitude: 37.33, kCGImagePropertyGPSLatitudeRef: "N",
                ]
            ]
            return try commented(make(as: .jpeg, width: 600, height: 600, properties: place))
        case .comment:
            return try commented(make(as: .jpeg, width: 600, height: 600))
        case .afterTheEnd:
            return try make(as: .jpeg, width: 600, height: 600) + secret
        case .textChunk:
            let png = try make(as: .png, width: 600, height: 600, transparent: true)
            var text = Data()
            text.appendChunk("tEXt", Data("Location".utf8) + Data([0]) + secret)
            // Before IEND, the last chunk: its length, type and CRC.
            return png.dropLast(12) + text + png.suffix(12)
        }
    }

    /// `jpeg` with ``secret`` in a comment segment after its start.
    private static func commented(_ jpeg: Data) -> Data {
        var comment = Data([0xFF, 0xFE])
        let length = UInt16(2 + secret.count)
        comment.append(contentsOf: [UInt8(length >> 8), UInt8(length & 0xFF)])
        comment.append(secret)
        return jpeg.prefix(2) + comment + jpeg.dropFirst(2)
    }
}

extension Data {
    /// Appends `value`, its most significant byte first.
    mutating func append(bigEndian value: UInt32) {
        append(contentsOf: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: value >> $0) })
    }

    /// Appends a PNG chunk of `type` holding `body`, with its length and
    /// its CRC-32.
    mutating func appendChunk(_ type: String, _ body: Data) {
        append(bigEndian: UInt32(body.count))
        let typed = Data(type.utf8) + body
        append(typed)
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in typed {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        append(bigEndian: ~crc)
    }
}
