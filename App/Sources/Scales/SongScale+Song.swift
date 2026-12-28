import Library
import Practice
import PracticeVocabulary
import Theory

extension SongScale {
    /// The scale of `song`'s confirmed key, as the person plays it at
    /// their Key, `shift`, in a shape they know of the scales they
    /// `passed`; nil without one.
    init?(of song: Song, at shift: KeyShift, passed: Set<String>) {
        self.init(
            songName: song.name, confirmed: song.facts.key.chosen, shift: shift, passed: passed)
    }
}
