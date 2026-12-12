import AudioEngine
import Foundation
import Metronome

/// The song's own click as the click hand-off (``ClickHandOff``) has it.
extension PlayerModel {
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
        ClickHandOff.Song(beatsFound: hasBeats, isPlaying: isPlaying, click: songClick.handOffClick)
    }
}

/// The beat lights for the song's own click.
extension PlayerModel {
    /// The beat of the bar the song's own click last played, 0 the
    /// accented one, for the beat lights: a count-in's, as the Metronome
    /// window lights its own, its click on or off, as the count-in sounds
    /// either way; then the song's as it plays, or played on while
    /// paused; nil while none is heard.
    var clickBeatHeard: Int? {
        if let countIn = player?.countInBeatHeard { return countIn }
        guard let beats = songClick.beats, let frame = songClick.frameHeard(atSpeed: speed)
        else { return nil }
        return beats.lastClick(atOrBefore: frame, grid: clickGrid).map(bar.beat(ofClick:))
    }
}
