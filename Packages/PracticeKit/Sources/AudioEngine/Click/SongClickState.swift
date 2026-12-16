import Foundation
import PracticeVocabulary

/// A song's own click as the main actor keeps it beside the song: on or
/// off at a level (``SongClickSetting``), held silent while another click
/// is heard, and the click played on over the paused song
/// (``PlayedOnCount``). The app's model tells it each step of the click
/// hand-off and each event of the song, and the player's control follows
/// what it says (``heardVolume``, ``isPlayedOn``), so what decides the
/// click played on, and the beat lights' count of it, is here, where a
/// test can run it in the app's order. Every event has an answer in every
/// state, so none throws: one that doesn't concern it leaves it as it
/// is. Only playing it on is refused, asked of a click that's off or
/// while the song plays, which the hand-off rules out.
public struct SongClickState: Equatable, Sendable {
    /// On or off, and how loud.
    public private(set) var setting: SongClickSetting
    /// Whether it is held silent, as set and unsaved, while another click
    /// is heard.
    public private(set) var isHeld = false
    /// The click played on over the paused song, and where the beat
    /// lights count it from.
    public private(set) var playedOn = PlayedOnCount.notPlayedOn

    /// The click as `setting` says, not held, none played on.
    public init(setting: SongClickSetting = SongClickSetting()) {
        self.setting = setting
    }

    /// How loud it plays while on, kept while it is off.
    public var level: Float {
        get { setting.level }
        set { setting.level = newValue }
    }

    /// What the song's player plays it at: its level while on, silent
    /// while off or held.
    public var heardVolume: Float { isHeld ? 0 : setting.volume }

    /// Whether the song's callback plays it on: the player's control's
    /// flag (``PracticePlayer/isClickPlayedOn``).
    public var isPlayedOn: Bool { playedOn.isPlayedOn }

    /// The song frame the click heard is at, `now`, the song at
    /// `position` and playing or not, at `speed` and `rate` frames a
    /// second, for the beat lights (``PlayedOnCount/frameHeard(songAt:isPlaying:at:speed:rate:)``);
    /// nil while it is off or held, unheard.
    public func frameHeard(
        songAt position: Int, isPlaying: Bool, at now: TimeInterval, speed: Double, rate: Double
    ) -> Int? {
        guard setting.isOn, !isHeld else { return nil }
        return playedOn.frameHeard(
            songAt: position, isPlaying: isPlaying, at: now, speed: speed, rate: rate)
    }
}

/// The click hand-off's steps, and the setup read beside the song.
extension SongClickState {
    /// Turns it on.
    public mutating func turnOn() {
        setting.turnOn()
    }

    /// Turns it off: a click played on stops.
    public mutating func turnOff() {
        setting.turnOff()
        playedOn.stop()
    }

    /// Why it can't be played on: a mistake of its caller's, as the
    /// hand-off plays on only a click that is on, over a paused song.
    public enum Refusal: Error, Equatable {
        /// It is off.
        case off
        /// The song plays: Play handed it over, or stopped it.
        case songPlays
    }

    /// Plays it on, `now`, from song frame `frame`, where the song is
    /// paused; one played on already goes on as it is.
    public mutating func playOn(songAt frame: Int, at now: TimeInterval) throws(Refusal) {
        guard setting.isOn else { throw .off }
        switch playedOn {
        case .handingOver, .stoppedAtPlay: throw .songPlays
        case .notPlayedOn, .playingOn: playedOn.playOn(from: frame, at: now)
        }
    }

    /// Stops playing it on while the song is paused; it stays on for Play.
    public mutating func stopPlayingOn() {
        playedOn.stop()
    }

    /// Holds it silent while another click is heard.
    public mutating func hold() {
        isHeld = true
    }

    /// Lets go of a hold, `now`, the song at song frame `frame`: held, the
    /// renderer stopped a click played on, and plays it on again from
    /// where the song stands, so the lights count from there.
    public mutating func letGo(songAt frame: Int, at now: TimeInterval) {
        guard isHeld else { return }
        isHeld = false
        playedOn.letGo(songAt: frame, at: now)
    }

    /// The setup saved beside the song, read as it opens: as the person
    /// last left the click. Off, none plays on.
    public mutating func useSaved(_ saved: SongClickSetting) {
        setting = saved
        if !saved.isOn { playedOn.stop() }
    }
}

/// The song's events.
extension SongClickState {
    /// Play was pressed, before the hand-off hears of it: a click played
    /// on but held silent was never heard, and stops, so the hold let go
    /// as the song starts doesn't play it on from where the song paused,
    /// the song waiting for it.
    public mutating func playPressed() {
        if isHeld { playedOn.stopAtPlay() }
    }

    /// Play, in the same change of the player's control as the song
    /// starts: a click played on hands over to the song's own.
    public mutating func songPlays() {
        playedOn.handOver()
    }

    /// Play with a count-in, in the same change of the player's control
    /// as the song starts: the count-in counts the song in itself, and the
    /// song's callback stops a click played on.
    public mutating func songCountedIn() {
        playedOn.stopAtPlay()
    }

    /// The player reports the click played on no longer heard
    /// (``PracticePlayer/isClickPlayedOnHeard``), the song's own click
    /// taking over from it: a click played on handing over is done.
    public mutating func clickHandedOver() {
        playedOn.clickHandedOver()
    }

    /// The input of Record, or of a run, couldn't start, `now`, the song
    /// at song frame `frame`, before the song pauses again: a click
    /// played on before Play plays on again from where the song stands,
    /// while the click is on; one Play never reached goes on as it is.
    public mutating func inputFailedToStart(songAt frame: Int, at now: TimeInterval) {
        guard setting.isOn else { return }
        playedOn.playOnAgain(from: frame, at: now)
    }

    /// The song paused: what Play began over a click played on is done.
    public mutating func songPaused() {
        playedOn.songPaused()
    }

    /// The song moved while paused, to song frame `frame`, `now`: a click
    /// played on starts again there.
    public mutating func songMoved(to frame: Int, at now: TimeInterval) {
        playedOn.songMoved(to: frame, at: now)
    }

    /// The speed changed, `now`, from `old`: a click played on counts on
    /// at the new one from where it is, `rate` frames a second.
    public mutating func speedChanged(from old: Double, at now: TimeInterval, rate: Double) {
        playedOn.followSpeed(from: old, at: now, rate: rate)
    }
}
