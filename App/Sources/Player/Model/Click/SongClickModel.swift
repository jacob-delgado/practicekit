import AudioEngine
import Foundation
import Metronome
import Observation

/// A song's own click, on its found beats: on or off at a level, as the
/// person set it and kept beside the song; held silent while another
/// click is heard (``ClickHandOff/holdsTheSongsOwnClick``); and played on
/// while the song is paused, counted for the beat lights. What it does is
/// the package's ``SongClickState``, told each event here; the song's
/// player follows it. Its song's model (``PlayerModel``) tells it what
/// the song does.
///
/// The click hand-off turns it on or off, plays it on or stops it, and
/// holds it or lets it go, through ``carryOut(_:)`` with a step only the
/// hand-off can make (``ClickOwners``, by the app's ``Click``), so
/// nothing changes it around the hand-off. Besides: the person sets its
/// level, the setup saved beside the song is read as it opens or again
/// (``useSaved(_:)``), and the song's events carry the click played on
/// along with the song, undoing at most what its own Play began.
@MainActor
@Observable
final class SongClickModel {
    /// On or off at a level, held or not, and the click played on, which
    /// the song's player follows.
    private(set) var state = SongClickState() {
        didSet {
            tellThePlayer()
            if state.setting != oldValue.setting { settingChanged() }
        }
    }
    /// The beats it plays, which go on past the last found; nil until
    /// they are found.
    @ObservationIgnored var beats: BeatList?
    /// The song's player, once it is ready, which plays the click
    /// (``use(_:)``).
    @ObservationIgnored private(set) var player: PracticePlayer?
    /// Whether the song plays, as its model says.
    private let isSongPlaying: () -> Bool
    /// Told as the setting changes, to keep it beside the song.
    private let settingChanged: () -> Void

    /// The click of a song whose model says whether it plays,
    /// `isSongPlaying`, and keeps the setting as `settingChanged` tells
    /// it; off until the setup beside the song is read.
    init(isSongPlaying: @escaping () -> Bool, settingChanged: @escaping () -> Void) {
        self.isSongPlaying = isSongPlaying
        self.settingChanged = settingChanged
    }

    /// On or off, and how loud.
    var setting: SongClickSetting { state.setting }

    /// Whether it clicks.
    var isOn: Bool { state.setting.isOn }

    /// Whether it is held silent, as set and unsaved, while the metronome
    /// is the click (``ClickHandOff/holdsTheSongsOwnClick``).
    var isHeld: Bool { state.isHeld }

    /// How loud it plays while on, kept while it is off.
    var level: Float {
        get { state.level }
        set { state.level = newValue }
    }

    /// As the click hand-off sees it.
    var handOffClick: ClickHandOff.Song.Click {
        guard state.setting.isOn else { return .off }
        return state.isPlayedOn && !isSongPlaying() ? .playsOn : .on
    }

    /// The clock the click played on is counted by.
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Where the song stands, for the click played on.
    private var songAt: Int { player?.position ?? 0 }

    /// Plays through `player`, the song's once it is ready, telling it how
    /// loud the click plays and whether it plays on.
    func use(_ player: PracticePlayer?) {
        self.player = player
        tellThePlayer()
    }

    /// Tells the player what the state says: how loud, and whether the
    /// click plays on.
    private func tellThePlayer() {
        player?.clickVolume = state.heardVolume
        player?.isClickPlayedOn = state.isPlayedOn
    }
}

/// Changing it: by the click hand-off, and as the song's setup is read.
extension SongClickModel {
    /// Changes the one thing `step`, the hand-off's, says.
    func carryOut(_ step: SongClickStep) {
        switch step.change {
        case .turnOn: state.turnOn()
        case .turnOff: state.turnOff()
        case .playOn: playWhilePaused()
        case .stopPlayingOn: state.stopPlayingOn()
        case .hold: state.hold()
        case .letGo: state.letGo(songAt: songAt, at: Self.now)
        }
    }

    /// The setup saved beside the song, read as it opens: as the person
    /// last left the click.
    func useSaved(_ saved: SongClickSetting) {
        state.useSaved(saved)
    }

    /// Plays it on while the song is paused, from where it stands, in the
    /// song's own callback. The hand-off asks only over a paused song
    /// whose click is on; asked otherwise is its mistake.
    private func playWhilePaused() {
        guard player != nil else { return }
        guard !isSongPlaying() else {
            return Mistake.report("The song's click was played on while the song plays")
        }
        do {
            try state.playOn(songAt: songAt, at: Self.now)
        } catch {
            Mistake.report("The song's click was played on, refused: \(error)")
        }
    }
}

/// Following the song as it plays, pauses and moves.
extension SongClickModel {
    /// Play was pressed, before the hand-off hears of it: a click played
    /// on but held silent, never heard, stops.
    func playPressed() {
        state.playPressed()
    }

    /// Play, in the same change of the player's controls as the song
    /// starts: the click played on hands over to the song's own.
    func songPlays() {
        state.songPlays()
    }

    /// Play with a count-in, in the same change of the player's controls
    /// as the song starts: the click played on stops.
    func songCountedIn() {
        state.songCountedIn()
    }

    /// The player reports the song heard moving: a click played on
    /// handing over is done. Told every time the position is read while
    /// playing, so it changes the state only when that ends a hand-over.
    func songHeardMoving() {
        var next = state
        next.songHeardMoving()
        if next != state { state = next }
    }

    /// The input of Record, or of a run, couldn't start, before the song
    /// pauses again: a click played on before Play plays on again.
    func inputFailedToStart() {
        state.inputFailedToStart(songAt: songAt, at: Self.now)
    }

    /// The song paused: what Play began over a click played on is done.
    func songPaused() {
        state.songPaused()
    }

    /// The song moved while paused: a click played on starts again there.
    func songMoved() {
        guard !isSongPlaying(), player != nil else { return }
        state.songMoved(to: songAt, at: Self.now)
    }

    /// The speed changed from `old`: the click played on counts on at the
    /// new one from where it is.
    func followSpeed(from old: Double) {
        guard let player else { return }
        state.speedChanged(from: old, at: Self.now, rate: player.sampleRate)
    }

    /// The song frame the click heard is at, at `speed`, for the beat
    /// lights: the song's as it plays, or the click's played on while
    /// paused, and after Play until the song is heard moving; nil while
    /// it is off or held.
    func frameHeard(atSpeed speed: Double) -> Int? {
        guard let player else { return nil }
        return state.frameHeard(
            songAt: player.position, isPlaying: isSongPlaying(), at: Self.now, speed: speed,
            rate: player.sampleRate)
    }
}
