import AVFoundation
import AudioToolbox
import Foundation

/// What a song file says about itself: its title, artist, album and
/// artwork, from the tags a store or ripper embedded.
public struct SongTags: Equatable, Sendable {
    /// The song's title.
    public var title: String?
    /// The performer.
    public var artist: String?
    /// The album.
    public var album: String?
    /// The embedded artwork image (usually JPEG or PNG).
    public var artwork: Data?

    /// Tags with the given values; none by default.
    public init(
        title: String? = nil, artist: String? = nil, album: String? = nil, artwork: Data? = nil
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.artwork = artwork
    }

    /// The tags in `file`. A file without tags, or one AVFoundation cannot
    /// read, has none: tags are a nicety, never a reason to fail an import.
    /// The title is ``title(of:)``'s.
    public static func read(from file: URL) async -> SongTags {
        let items: [AVMetadataItem]
        do {
            items = try await AVURLAsset(url: file).load(.commonMetadata)
        } catch {
            return SongTags()
        }
        var tags = SongTags(title: title(of: file))
        for item in items {
            switch item.commonKey {
            case .commonKeyArtist: tags.artist = await value(of: item, .stringValue)
            case .commonKeyAlbumName: tags.album = await value(of: item, .stringValue)
            case .commonKeyArtwork: tags.artwork = await value(of: item, .dataValue)
            default: break
            }
        }
        return tags
    }

    /// The artwork embedded in `file`; nil when the file, read, has none.
    /// Throws when it can't be read: unlike ``read(from:)``, whose tags
    /// are a nicety, this is all Save Artwork Again reads it for, and a
    /// read that fails now may not next time.
    public static func artwork(of file: URL) async throws -> Data? {
        let items = try await AVURLAsset(url: file).load(.commonMetadata)
        guard let artwork = items.first(where: { $0.commonKey == .commonKeyArtwork }) else {
            return nil
        }
        return try await artwork.load(.dataValue)
    }

    /// The title tag of `file`, read at once, as the library is searched
    /// for the song a file holds before it is imported; nil when it has
    /// none, or it can't be read. Read by Audio Toolbox, which reads it
    /// in place, never by AVFoundation, which loads it asynchronously.
    public static func title(of file: URL) -> String? {
        var opened: AudioFileID?
        guard AudioFileOpenURL(file as CFURL, .readPermission, 0, &opened) == noErr,
            let audio = opened
        else { return nil }
        defer { AudioFileClose(audio) }
        var size = UInt32(MemoryLayout<Unmanaged<CFDictionary>?>.size)
        var info: Unmanaged<CFDictionary>?
        guard AudioFileGetProperty(audio, kAudioFilePropertyInfoDictionary, &size, &info) == noErr,
            let dictionary = info?.takeRetainedValue() as? [String: Any],
            let title = dictionary[kAFInfoDictionary_Title] as? String
        else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The value of one tag, or nil when it can't be read: that tag is
    /// skipped, and the others still read.
    private static func value<Value: Sendable>(
        of item: AVMetadataItem, _ property: AVAsyncProperty<AVMetadataItem, Value?>
    ) async -> Value? {
        do {
            return try await item.load(property)
        } catch {
            return nil
        }
    }
}
