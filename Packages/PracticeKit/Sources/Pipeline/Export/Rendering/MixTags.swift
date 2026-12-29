import AVFoundation
import Audio
import CoreGraphics
import Foundation
import ImageIO
import Library
import UniformTypeIdentifiers

/// What a song's mixes are tagged with: its title as each mix names it,
/// its artist and album, and its cover, read once a song.
struct MixTags {
    /// The song's cover, as its mixes' tags carry it.
    enum Cover: Equatable {
        /// The song has none.
        case none
        /// The picture, as JPEG or PNG.
        case picture(Data)
        /// The song has one, but it can't go in, and why: its mixes are
        /// made without it, and play the same.
        case leftOut(ExportReport.CoverLeftOut)
    }

    /// The song tagged.
    let song: Song
    /// Its cover.
    let cover: Cover

    /// The tags of `song`'s mixes, its cover read from its folder.
    init(_ song: Song) {
        self.song = song
        cover = Self.cover(of: song)
    }

    /// The tags of the mix `variant`, for an MP3's ID3v2 tag.
    func mp3(for variant: ExportVariant) -> MP3Encoder.Tags {
        MP3Encoder.Tags(
            title: variant.title(song: song.name, tempo: song.tempo.bpm),
            artist: song.facts.artist,
            album: ExportVariant.albumTag(of: song.facts.album),
            artwork: picture)
    }

    /// The same tags as ``mp3(for:)``'s, for an M4A.
    func metadata(for variant: ExportVariant) -> [AVMetadataItem] {
        var items = [
            Self.item(
                .commonIdentifierTitle,
                variant.title(song: song.name, tempo: song.tempo.bpm) as NSString),
            Self.item(
                .commonIdentifierAlbumName,
                ExportVariant.albumTag(of: song.facts.album) as NSString),
        ]
        if let artist = song.facts.artist {
            items.append(Self.item(.commonIdentifierArtist, artist as NSString))
        }
        if let picture {
            items.append(Self.item(.commonIdentifierArtwork, picture as NSData))
        }
        return items
    }

    /// Why `mixes` of `format`, made or retagged with these tags, have no
    /// cover though the song has one, and their format carries one
    /// (``carriesCover(_:)``); nil when none is left out.
    func leavesCoverOut(
        of mixes: Int, as format: AudioFileFormat
    ) -> ExportReport.CoverLeftOut? {
        guard case .leftOut(let why) = cover, mixes > 0, Self.carriesCover(format) else {
            return nil
        }
        return why
    }

    /// Whether a mix of `format` carries a cover: an MP3's ID3 tag does,
    /// and an M4A's, but FLAC and WAV mixes carry no tags at all.
    static func carriesCover(_ format: AudioFileFormat) -> Bool {
        format == .mp3 || format.carriesTags
    }

    private var picture: Data? {
        guard case .picture(let picture) = cover else { return nil }
        return picture
    }

    /// The cover of `song` for its mixes' tags. One that can't go in is
    /// left out, to be said: a file that couldn't be read from its disk
    /// apart from one that isn't a picture, as Separate Again brings a
    /// cover only for the second.
    private static func cover(of song: Song) -> Cover {
        guard let url = song.coverArt?.url else { return .none }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            // The mixes play the same without it; the export says so.
            return .leftOut(.fileUnreadable)
        }
        do {
            return .picture(try picture(of: data))
        } catch {
            // Not a picture ImageIO reads: the export says so.
            return .leftOut(.notAPicture)
        }
    }

    /// `cover` as JPEG or PNG, the pictures both an MP3's tag takes and an
    /// M4A's names, once ImageIO has read it whole: a JPEG or PNG as it
    /// is, any other picture, as HEIC or TIFF, converted
    /// (``converted(_:clear:)``).
    /// A cover that is only a picture's first bytes isn't one, so LAME,
    /// which looks only at those bytes, is never handed it. One cut short
    /// further in reads as whole, and goes in as it is.
    private static func picture(of cover: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(cover as CFData, nil),
            CGImageSourceGetStatus(source) == .statusComplete,
            let image = CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { throw NotAPicture() }
        if let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
            type.conforms(to: .jpeg) || type.conforms(to: .png)
        {
            return cover
        }
        return try converted(source, clear: image.isPartlyClear)
    }

    /// The longest side, in pixels, of a converted cover. Each of a song's
    /// mixes carries its own copy, a song a dozen or more, and a phone at
    /// its widest or a car's screen shows a cover at not much more, so a
    /// photo's 4000 pixels would make every mix megabytes larger for
    /// nothing anyone sees.
    static let largestConvertedSide = 1400

    /// The picture `source` reads, as JPEG, or as PNG where it is partly
    /// `clear`, which JPEG can't keep: turned upright as it is stored to
    /// show, as a portrait photo from an iPhone is stored on its side,
    /// for a player that ignores how a tag's picture is stored, and made
    /// no larger than ``largestConvertedSide``.
    private static func converted(_ source: CGImageSource, clear: Bool) throws -> Data {
        let upright: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: largestConvertedSide,
        ]
        guard
            let image = CGImageSourceCreateThumbnailAtIndex(
                source, 0, upright as CFDictionary)
        else { throw NotAPicture() }
        // The picture as stored says whether it is clear anywhere: the
        // turned copy's pixels have room for clearness either way.
        let format: UTType = clear ? .png : .jpeg
        let converted = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                converted, format.identifier as CFString, 1, nil)
        else { throw NotAPicture() }
        CGImageDestinationAddImage(
            destination, image,
            [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw NotAPicture() }
        return converted as Data
    }

    /// A cover ImageIO can't read, or can't write again as JPEG or PNG.
    private struct NotAPicture: Error {}

    private static func item(
        _ identifier: AVMetadataIdentifier, _ value: any NSCopying & NSObjectProtocol
    ) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = value
        return item
    }
}

extension CGImage {
    /// Whether the picture has transparency to keep.
    fileprivate var isPartlyClear: Bool {
        switch alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly: true
        case .none, .noneSkipFirst, .noneSkipLast: false
        @unknown default: true
        }
    }
}
