import AVFoundation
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
    public static func read(from file: URL) async -> SongTags {
        let items: [AVMetadataItem]
        do {
            items = try await AVURLAsset(url: file).load(.commonMetadata)
        } catch {
            return SongTags()
        }
        var tags = SongTags()
        for item in items {
            switch item.commonKey {
            case .commonKeyTitle: tags.title = await value(of: item, .stringValue)
            case .commonKeyArtist: tags.artist = await value(of: item, .stringValue)
            case .commonKeyAlbumName: tags.album = await value(of: item, .stringValue)
            case .commonKeyArtwork: tags.artwork = await value(of: item, .dataValue)
            default: break
            }
        }
        return tags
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
