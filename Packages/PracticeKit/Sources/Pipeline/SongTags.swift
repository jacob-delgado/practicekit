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
        guard let items = try? await AVURLAsset(url: file).load(.commonMetadata) else {
            return SongTags()
        }
        var tags = SongTags()
        for item in items {
            switch item.commonKey {
            case .commonKeyTitle: tags.title = try? await item.load(.stringValue)
            case .commonKeyArtist: tags.artist = try? await item.load(.stringValue)
            case .commonKeyAlbumName: tags.album = try? await item.load(.stringValue)
            case .commonKeyArtwork: tags.artwork = try? await item.load(.dataValue)
            default: break
            }
        }
        return tags
    }
}
