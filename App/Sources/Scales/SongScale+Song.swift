import AudioEngine
import Library
import Practice

extension SongScale {
    /// The scale of `song`'s confirmed key, as its saved Key shift plays
    /// it; nil without one. Only offered: a file that can't be read counts
    /// as none, and is left for the song's own screen to say.
    init?(of song: Song) {
        let key = SongFile.peek(SongKey.self, from: SongKey.url(in: song.folder))
        let settings = SongFile.peek(SongSettings.self, from: SongSettings.url(in: song.folder))
        self.init(songName: song.name, confirmed: key?.chosen, shift: settings?.keyShift ?? .none)
    }
}
