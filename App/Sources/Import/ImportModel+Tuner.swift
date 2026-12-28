import Journal
import PracticeVocabulary

extension ImportModel {
    /// Whether the person `people` has practicing, as a song arrives, has
    /// Match Your Tuner on for it, as they keep it in the player, from
    /// `journal`: on, as by default, while nobody practices.
    static func correctsTuning(
        for people: PeopleModel, in journal: Journal
    ) -> @MainActor (SongID) -> Bool {
        { song in
            guard let person = people.current else { return SongSettings().correctsTuning }
            do {
                return try journal.songSettings(of: song, for: person).correctsTuning
            } catch {
                // Only what the song's row says of its pitch: the player
                // opens a song whose setup can't be read as by default,
                // which is what is said, and says itself what failed.
                return SongSettings().correctsTuning
            }
        }
    }
}
