import PracticeVocabulary

extension LibraryScanner {
    /// ``scan(in:fileManager:)`` away from the caller's actor, as a window
    /// lists its songs: reading each song's folder and parsing its info is
    /// file work the main thread mustn't wait on.
    @concurrent
    public static func scanInBackground(in location: LibraryLocation) async throws -> Scan {
        try scan(in: location)
    }

    /// The IDs of every song folder in the library, from the listing of
    /// its songs alone, away from the caller's actor: no song's folder or
    /// tracks are opened. What a reply needs, which names its songs by
    /// their IDs, a song's title being the journal's. Throws when the
    /// library's own folders can't be read.
    @concurrent
    public static func songIDs(in location: LibraryLocation) async throws -> Set<SongID> {
        Set(try SongFolder.songFolders(in: location).map(\.id))
    }
}
