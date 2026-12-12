import AudioEngine
import Foundation
import Metronome
import Observation

/// A song's own click, on its found beats: on or off at a level, as the
/// person set it and kept beside the song; held silent while another
/// click is heard (``ClickHandOff/holdsTheSongsOwnClick``); and played on
/// while the song is paused, counted for the beat lights. Its song's
/// model (``PlayerModel``) tells it what the song does.
///
/// Only the click hand-off turns it on or off, plays it on or holds it,
/// through ``carryOut(_:)`` (``ClickOwners``, by the app's ``Click``), so
/// nothing changes it around the hand-off; the person sets its level.
@MainActor
@Observable
final class SongClickModel {
    /// On or off, and how loud.
    private(set) var setting = SongClickSetting() {
        didSet {
            if !setting.isOn { pausedClick.stop() }
            player?.clickVolume = heardVolume
            onSettingChanged?()
        }
    }
    /// Whether it plays on while the song is paused, from where it
    /// stands (``ClickHandOff/Song/Click/playsOn``), and where the beat
    /// lights count it from: Play hands it to the song's own. The
    /// player's control follows it.
    private(set) var pausedClick = PausedClick.notPlayedOn {
        didSet { player?.clickPlaysOn = pausedClick.playsOn }
    }
    /// The beats it plays, which go on past the last found; nil until
    /// they are found.
    @ObservationIgnored var beats: BeatList?
    /// Whether it is held silent, as set and unsaved, while the metronome
    /// is the click (``ClickHandOff/holdsTheSongsOwnClick``).
    private(set) var isHeld = false {
        didSet {
            player?.clickVolume = heardVolume
            if oldValue, !isHeld, let player {
                pausedClick.letGo(songAt: player.position, at: Self.now)
            }
        }
    }
    /// The song's player, once it is ready, which plays the click.
    @ObservationIgnored var player: PracticePlayer? {
        didSet {
            player?.clickVolume = heardVolume
            player?.clickPlaysOn = pausedClick.playsOn
        }
    }
    /// Whether the song plays, as its model says.
    @ObservationIgnored var isSongPlaying: () -> Bool = { false }
    /// Told as the setting changes, to keep it beside the song.
    @ObservationIgnored var onSettingChanged: (() -> Void)?

    /// Whether it clicks.
    var isOn: Bool { setting.isOn }

    /// How loud it plays while on, kept while it is off.
    var level: Float {
        get { setting.level }
        set { setting.level = newValue }
    }

    /// What the song's player plays it at: its level while on, silent
    /// while off or held.
    var heardVolume: Float { isHeld ? 0 : setting.volume }

    /// As the click hand-off sees it.
    var handOffClick: ClickHandOff.Song.Click {
        guard setting.isOn else { return .off }
        return pausedClick.playsOn && !isSongPlaying() ? .playsOn : .on
    }

    /// The clock the click played on is counted by.
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

/// Changing it: by the click hand-off, and as the song's setup is read.
extension SongClickModel {
    /// Changes the one thing `step`, the hand-off's, says.
    func carryOut(_ step: SongClickStep) {
        switch step {
        case .turnOn: setting.turnOn()
        case .turnOff: setting.turnOff()
        case .playOn: playWhilePaused()
        case .stopPlayingOn: pausedClick.stop()
        case .hold: isHeld = true
        case .letGo: isHeld = false
        }
    }

    /// The setup saved beside the song, read as it opens: as the person
    /// last left the click.
    func useSaved(_ saved: SongClickSetting) {
        setting = saved
    }

    /// Plays it on while the song is paused, from where it stands, in the
    /// song's own callback; it must be on.
    private func playWhilePaused() {
        guard setting.isOn, !isSongPlaying(), let player else { return }
        pausedClick.playOn(from: player.position, at: Self.now)
    }
}

/// Following the song as it plays, pauses and moves.
extension SongClickModel {
    /// Play, over a click played on but held silent, which was never
    /// heard: it stops first, so it doesn't play on from where the song
    /// paused, the song waiting for it.
    func stopIfHeld() {
        if isHeld { pausedClick.stop() }
    }

    /// Play, in the same change of the player's controls as the song
    /// starts: the click played on hands over to the song's own, and the
    /// lights count it until the song is heard moving.
    func handOverToTheSong() {
        pausedClick.handOver()
    }

    /// The song paused: a click handing over is done; one still played
    /// on, as Record that couldn't start leaves it, goes on.
    func songPaused() {
        pausedClick.songPaused()
    }

    /// A run that played the song couldn't start its input, and paused
    /// it again: a click played on before, `wasPlayingOn`, plays on again
    /// from where the song stands, as the hand-off last left it.
    func runFailedToStart(wasPlayingOn: Bool) {
        if wasPlayingOn { playWhilePaused() }
    }

    /// The song moved while paused: a click played on starts again there.
    func songMoved() {
        guard !isSongPlaying(), let player else { return }
        pausedClick.songMoved(to: player.position, at: Self.now)
    }

    /// The speed changed from `old`: the click played on counts on at the
    /// new one from where it is.
    func followSpeed(from old: Double) {
        guard let player else { return }
        pausedClick.followSpeed(from: old, at: Self.now, rate: player.sampleRate)
    }

    /// The song frame the click heard is at, at `speed`: the song's as it
    /// plays, or the click's played on while paused, and after Play, until
    /// the song is heard moving.
    func frameHeard(atSpeed speed: Double) -> Int? {
        guard let player else { return nil }
        return pausedClick.frameHeard(
            songAt: player.position, isPlaying: isSongPlaying(), at: Self.now, speed: speed,
            rate: player.sampleRate)
    }
}
