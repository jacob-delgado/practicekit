import Coaching
import Practice

/// A song step played with the click where its separated tracks are gone,
/// so the day's main step isn't lost (docs/design.md, *Session*).
extension SessionModel {
    /// The click in place of the step's song, on a step that counts runs,
    /// while the song's tracks can't play; nil otherwise, as once the song
    /// is imported again.
    var stepClickInstead: SongsPlayable.ClickInstead? {
        guard case .withClick(let click) = stepSongPlayability else { return nil }
        return click
    }

    /// Whether the step plays its song with the click in place of its
    /// tracks.
    var stepPlaysWithClick: Bool { stepClickInstead != nil }

    /// Tells the coach how the step's song plays with the click, as the
    /// player tells it of a song it shows: at no tempo of the song's,
    /// against its full speed, with nothing of it heard, over what the
    /// step works on; off the click, that the click shows it no longer.
    func showClickInstead() {
        guard let played = playedWithClick(atBPM: nil) else {
            changePlaying { $0.clickEnded() }
            return
        }
        clickShows(played)
    }

    /// How a run with the click is played: at the click's tempo, against
    /// the song's full speed, to the click alone, with the song's guitar
    /// off, as nothing of the song plays, over what the step works on; nil
    /// off the click.
    func playedWithClick(atBPM bpm: Int?) -> HowPlayed? {
        guard let click = stepClickInstead, let focus = stepSong else { return nil }
        let covering =
            focus.part.map { PlayedStretch.section(id: $0.id, name: $0.name, loop: $0.seconds) }
            ?? .wholeSong
        return HowPlayed(
            tempoBPM: bpm, fullSpeedBPM: click.fullSpeedBPM, guitar: .silent, covering: covering,
            backing: .clickAlone)
    }

    /// Where the click starts for the step's song played with it: on the
    /// session's song, where it was left off (the tempo last held in the
    /// recent days, or else the last played at); full speed for
    /// another's, or one never played.
    func clickInsteadTempo(fullSpeedBPM: Int) -> Int {
        guard stepSong?.song == songID else { return fullSpeedBPM }
        return songBefore.leftOffBPM(on: record.startedAt) ?? fullSpeedBPM
    }
}
