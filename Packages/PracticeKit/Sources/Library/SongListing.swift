/// The songs a window lists, read away from the main thread after it
/// opens. Not read yet is not empty: until the first read ends, a screen
/// waits rather than say there are no songs, or plan a day without them.
public enum SongListing: Equatable, Sendable {
    /// The library hasn't been read yet.
    case notYetRead
    /// The songs the last read found: none in an empty library, or after
    /// a first read that failed.
    case listed([Song])

    /// The songs listed: none until the first read.
    public var songs: [Song] {
        guard case .listed(let songs) = self else { return [] }
        return songs
    }

    /// The listing after a read that failed: the songs listed stay, as a
    /// read again that fails takes none away, and a library never read is
    /// listed empty, so its screens stop waiting while the problem is said.
    public func afterFailedRead() -> SongListing {
        guard case .notYetRead = self else { return self }
        return .listed([])
    }
}
