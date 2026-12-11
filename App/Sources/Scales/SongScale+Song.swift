import AudioEngine
import Library
import Practice

extension SongScale {
    /// The scale of `song`'s confirmed key, as its saved Key shift plays
    /// it, in a shape the person knows of the scales they `passed`; nil
    /// without one. Only offered: a file that can't be read counts as
    /// none, and is left for the song's own screen to say.
    init?(of song: Song, passed: Set<String>) {
        let key = SongFile.peek(SongKey.self, from: SongKey.url(in: song.folder))
        let settings = SongFile.peek(SongSettings.self, from: SongSettings.url(in: song.folder))
        self.init(
            songName: song.name, confirmed: key?.chosen, shift: settings?.keyShift ?? .none,
            passed: passed)
    }
}
