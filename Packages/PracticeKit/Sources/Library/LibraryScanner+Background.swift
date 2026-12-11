extension LibraryScanner {
    /// ``scan(in:fileManager:)`` away from the caller's actor, as a window
    /// lists its songs: reading each song's folder and parsing its info is
    /// file work the main thread mustn't wait on.
    @concurrent
    public static func scanInBackground(in location: LibraryLocation) async throws -> Scan {
        try scan(in: location)
    }
}
