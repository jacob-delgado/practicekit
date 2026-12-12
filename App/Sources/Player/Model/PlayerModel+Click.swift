import AudioEngine
import Foundation
import Metronome

/// The song's own click as the click hand-off (``ClickHandOff``) has it.
extension PlayerModel {
    /// What the renderer plays the click at: its level while on, silent
    /// while off or held.
    var heardClickVolume: Float { isClickHeld ? 0 : songClick.volume }

    /// "about 92 BPM": the tempo the song's own click plays at now, at
    /// its speed, about, as it follows the band where it drifts.
    var aboutClickTempo: String {
        clickTempoBPM.map { "about \($0) BPM" } ?? "the band's tempo"
    }

    /// What to know of the song's click's tempo, as the bar and the
    /// player's click switch both say it: "The song's tempo is 104" when
    /// the click can't play the tempo confirmed, or "Tempo estimated", in
    /// the Tempo row's word, until it is confirmed (Song Tempo); nil
    /// otherwise.
    var clickTempoCaveat: String? {
        guard song.info.isTempoConfirmed else { return "Tempo estimated" }
        // At a slower speed the two can round to one number: then it says
        // nothing more.
        guard let missed = tempoTheClickMisses, missed != clickTempoBPM else { return nil }
        return "The song's tempo is \(missed)"
    }

    /// The song as the hand-off sees it.
    var handOffSong: ClickHandOff.Song {
        ClickHandOff.Song(beatsFound: hasBeats, isPlaying: isPlaying, click: clickForHandOff)
    }

    /// The song's own click as the hand-off sees it.
    private var clickForHandOff: ClickHandOff.Song.Click {
        guard songClick.isOn else { return .off }
        return playsClickWhilePaused && !isPlaying ? .playsOnWhilePaused : .on
    }
}

/// The click played on while the song is paused, as the beat lights count
/// it: the renderer plays it on the audio thread, so here it is counted
/// from where and when it started, at the speed the song plays.
struct ClickPlayedOn {
    /// The song frame it counts from.
    let frame: Double
    /// When, in seconds of system uptime.
    let since: TimeInterval
    /// Where the song stands: after Play, until it is heard moving from
    /// there, it waits for its click, and the click played on goes on.
    let songAt: Int

    /// The song frame it is at now, at `speed`, `rate` frames a second.
    func frame(atSpeed speed: Double, rate: Double) -> Double {
        frame + (ProcessInfo.processInfo.systemUptime - since) * rate * speed
    }
}

/// The beat lights for the song's own click.
extension PlayerModel {
    /// The beat of the bar the song's own click last played, 0 the
    /// accented one, for the beat lights: as the song plays, or played on
    /// while paused; nil while none is heard.
    var clickBeatHeard: Int? {
        guard songClick.isOn, !isClickHeld, let player, let clickBeats,
            let frame = clickFrameHeard(on: player)
        else { return nil }
        return clickBeats.lastClick(atOrBefore: frame, grid: clickGrid).map(bar.beat(ofClick:))
    }

    /// The song frame the click heard is at: the song's as it plays, or
    /// the click's played on while paused, and after Play, until the song
    /// is heard moving.
    private func clickFrameHeard(on player: PracticePlayer) -> Int? {
        if let playedOn = clickPlayedOn, !isPlaying || player.position == playedOn.songAt {
            return Int(playedOn.frame(atSpeed: speed, rate: player.sampleRate))
        }
        return isPlaying ? player.position : nil
    }

    /// The click played on, counted from where the song stands now.
    func startClickPlayedOn() -> ClickPlayedOn? {
        guard let player else { return nil }
        let frame = player.position
        return ClickPlayedOn(
            frame: Double(frame), since: ProcessInfo.processInfo.systemUptime, songAt: frame)
    }

    /// The speed changed from `old`: the click played on counts on at the
    /// new one from where it is.
    func followSpeedWithClickPlayedOn(from old: Double) {
        guard let playedOn = clickPlayedOn, let player else { return }
        clickPlayedOn = ClickPlayedOn(
            frame: playedOn.frame(atSpeed: old, rate: player.sampleRate),
            since: ProcessInfo.processInfo.systemUptime, songAt: playedOn.songAt)
    }
}
