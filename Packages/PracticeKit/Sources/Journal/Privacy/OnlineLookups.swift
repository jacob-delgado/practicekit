import Foundation

/// What a person lets PracticeKit look up online for their songs: missing
/// cover art from Apple's iTunes Search API, and lyrics from LRCLIB. Each is
/// off until the person says yes.
public struct OnlineLookups: Equatable, Sendable {
    /// Whether missing cover art is looked up.
    public var coverArt: Bool
    /// Whether lyrics are looked up.
    public var lyrics: Bool

    /// Cover art and lyrics looked up or not; both off unless said.
    public init(coverArt: Bool = false, lyrics: Bool = false) {
        self.coverArt = coverArt
        self.lyrics = lyrics
    }
}

extension Person {
    /// What the person lets PracticeKit look up online; nil until they
    /// are asked.
    public var onlineLookups: OnlineLookups? {
        guard lookupsChosenAt != nil else { return nil }
        return OnlineLookups(coverArt: coverArtLookup, lyrics: lyricsLookup)
    }
}

extension Journal {
    /// Keeps `person`'s choice of what to look up online, made at `date`.
    public func setOnlineLookups(
        _ lookups: OnlineLookups, for person: Person, at date: Date
    )
        throws
    {
        try write {
            person.coverArtLookup = lookups.coverArt
            person.lyricsLookup = lookups.lyrics
            person.lookupsChosenAt = date
        }
    }
}
