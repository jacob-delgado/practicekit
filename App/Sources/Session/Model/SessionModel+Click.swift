import Practice

/// A song step played with the click where its separated tracks are gone,
/// so the day's main step isn't lost (docs/design.md, *Session*).
extension SessionModel {
    /// A song played with the click in place of its tracks: the tempo the
    /// click started at, and the song's full speed, which its runs are
    /// said against.
    struct ClickInstead: Equatable {
        let bpm: Int
        let fullSpeedBPM: Int
    }

    /// The click in place of the step's song, on a step that counts runs,
    /// while the song's tracks can't play; nil otherwise, as once the song
    /// is imported again.
    var stepClickInstead: ClickInstead? {
        guard step.countsReps, let path = stepSong?.path, !playableSongPaths.contains(path)
        else { return nil }
        return clickInstead[path]
    }

    /// Whether the step plays its song with the click in place of its
    /// tracks.
    var stepPlaysWithClick: Bool { stepClickInstead != nil }

    /// Plays the step's song with the click in place of its tracks, on
    /// this step and every later one on it that counts runs: the click
    /// starts at `bpm`, and runs are said against `fullSpeedBPM`.
    func playWithClick(at bpm: Int, fullSpeedBPM: Int) {
        guard let path = stepSong?.path else { return }
        clickInstead[path] = ClickInstead(bpm: bpm, fullSpeedBPM: fullSpeedBPM)
        showClickInstead()
    }

    /// Tells the coach how the step's song plays with the click, as the
    /// player tells it of a song it shows: at no tempo of the song's,
    /// against its full speed, with nothing of it heard, over what the
    /// step works on.
    func showClickInstead() {
        guard let played = playedWithClick(atBPM: nil) else { return }
        songPlaying = played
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
    /// session's song, the tempo last held, or one never held, the tempo it
    /// was last played at; full speed for another's, or one never played.
    func clickInsteadTempo(fullSpeedBPM: Int) -> Int {
        guard stepSong?.path == songPath else { return fullSpeedBPM }
        return songBefore.held.last?.bpm ?? songBefore.lastTempoBPM ?? fullSpeedBPM
    }
}
