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
        /// The picture, made again as JPEG or PNG.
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

    /// Whether the song's cover goes in its mixes: it has one, a picture.
    var hasPicture: Bool { picture != nil }

    private var picture: Data? {
        guard case .picture(let picture) = cover else { return nil }
        return picture
    }

    /// The cover of `song` for its mixes' tags. One that can't go in is
    /// left out, to be said: a file that couldn't be read from its disk
    /// apart from one that isn't a picture, as choosing artwork (Song ›
    /// Choose Artwork…) helps only the second.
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

    /// `cover` made again from its picture once ImageIO has read it whole
    /// (``CoverArt/converted(_:)``), as JPEG or PNG, the pictures both an
    /// MP3's tag takes and an M4A's names, whatever it was saved as: never
    /// its own bytes, which can carry more than the picture (a JPEG's
    /// comments, a PNG's text, bytes after the picture) to whoever the
    /// mix is shared with, from a cover a library kept as it came.
    /// A cover that is only a picture's first bytes isn't one, so LAME,
    /// which looks only at those bytes, is never handed it.
    private static func picture(of cover: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(cover as CFData, nil),
            CGImageSourceGetStatus(source) == .statusComplete,
            CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) != nil
        else { throw NotAPicture() }
        return try CoverArt.converted(source)
    }

    /// A cover ImageIO can't read whole.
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
