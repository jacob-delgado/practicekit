import Foundation
import PracticeVocabulary
import Theory

extension SongKey {
    /// `song`'s likely key, from its key as the journal keeps it and its
    /// chords typed or found; nil when there is nothing to go on. For a
    /// list of songs: a chords file that can't be read counts as none,
    /// and is left for the song's own screen to say.
    public static func likely(of song: Song) -> ModalScale? {
        let typed = SongFile.peek(SongChords.self, from: SongChords.url(in: song.folder))
        let found = SongFile.peek(ChordTimeline.self, from: ChordTimeline.url(in: song.folder))
        return song.facts.key.likely(
            typed: typed?.progression ?? [], found: found?.changes.map(\.chord) ?? [])
    }

    /// ``likely(of:)`` for each of `songs`, by its identity, read away
    /// from the caller's actor: each song is up to two files to read and
    /// parse, which a page listing songs by key mustn't wait on. A song
    /// with nothing to go on has none. Ends early, with what it has, once
    /// its task is cancelled.
    @concurrent
    public static func likelyKeys(of songs: [Song]) async -> [Song.ID: ModalScale] {
        var keys: [Song.ID: ModalScale] = [:]
        for song in songs {
            guard !Task.isCancelled else { break }
            keys[song.id] = likely(of: song)
        }
        return keys
    }
}
