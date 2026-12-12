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
            if !setting.isOn { playsWhilePaused = false }
            player?.clickVolume = heardVolume
            onSettingChanged?()
        }
    }
    /// Whether it plays on while the song is paused, from where it
    /// stands (``ClickHandOff/PausedClick/playsOn``): Play hands it to
    /// the song's own.
    private(set) var playsWhilePaused = false {
        didSet {
            player?.previewsClick = playsWhilePaused
            // Kept through Play, as it plays on until the song comes in.
            if playsWhilePaused {
                playedOn = startPlayedOn()
            } else if !isSongPlaying() {
                playedOn = nil
            }
        }
    }
    /// Where the click played on while paused counts from, for the beat
    /// lights; nil while none is (``ClickPlayedOn``).
    @ObservationIgnored private var playedOn: ClickPlayedOn?
    /// The beats it plays, continued to the song's end; nil until they
    /// are found.
    @ObservationIgnored var beats: BeatList?
    /// Whether it is held silent, as set and unsaved, while the metronome
    /// is the click (``ClickHandOff/holdsTheSongsOwnClick``).
    private(set) var isHeld = false {
        didSet {
            player?.clickVolume = heardVolume
            // Let go, the renderer plays the click on again from where the
            // song stands, and the lights count from there with it.
            if oldValue, !isHeld, playsWhilePaused { playedOn = startPlayedOn() }
        }
    }
    /// The song's player, once it is ready, which plays the click.
    @ObservationIgnored var player: PracticePlayer? {
        didSet { player?.clickVolume = heardVolume }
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
        return playsWhilePaused && !isSongPlaying() ? .playsOnWhilePaused : .on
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

/// Changing it: by the click hand-off, and as the song's setup is read.
extension SongClickModel {
    /// Changes the one thing `step`, the hand-off's, says.
    func carryOut(_ step: SongClickStep) {
        switch step {
        case .turnOn: setting.turnOn()
        case .turnOff: setting.turnOff()
        case .playOn: playWhilePaused()
        case .stopPlayingOn: playsWhilePaused = false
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
        guard setting.isOn, !isSongPlaying() else { return }
        playsWhilePaused = true
    }
}

/// Following the song as it plays, pauses and moves.
extension SongClickModel {
    /// Play, over a click played on but held silent, which was never
    /// heard: it stops first, so it doesn't play on from where the song
    /// paused, the song waiting for it.
    func stopIfHeld() {
        if isHeld { playsWhilePaused = false }
    }

    /// Play, in the same change of the player's controls as the song
    /// starts: the click played on hands over to the song's own, and the
    /// lights count it until the song is heard moving.
    func handOverToTheSong() {
        playsWhilePaused = false
    }

    /// The song paused: the click played on stops counting, unless it
    /// plays on, as Record that couldn't start leaves it.
    func songPaused() {
        if !playsWhilePaused { playedOn = nil }
    }

    /// A run that played the song couldn't start its input, and paused
    /// it again: a click played on before, `wasPlayingOn`, plays on again
    /// from where the song stands, as the hand-off last left it.
    func runFailedToStart(wasPlayingOn: Bool) {
        if wasPlayingOn { playWhilePaused() }
    }

    /// The song moved while paused: a click played on starts again there.
    func songMoved() {
        if !isSongPlaying(), playsWhilePaused { playedOn = startPlayedOn() }
    }

    /// The speed changed from `old`: the click played on counts on at the
    /// new one from where it is.
    func followSpeed(from old: Double) {
        guard let playedOn, let player else { return }
        self.playedOn = ClickPlayedOn(
            frame: playedOn.frame(atSpeed: old, rate: player.sampleRate),
            since: ProcessInfo.processInfo.systemUptime, songAt: playedOn.songAt)
    }

    /// The song frame the click heard is at, at `speed`: the song's as it
    /// plays, or the click's played on while paused, and after Play, until
    /// the song is heard moving.
    func frameHeard(atSpeed speed: Double) -> Int? {
        guard let player else { return nil }
        if let playedOn, !isSongPlaying() || player.position == playedOn.songAt {
            return Int(playedOn.frame(atSpeed: speed, rate: player.sampleRate))
        }
        return isSongPlaying() ? player.position : nil
    }

    /// The click played on, counted from where the song stands now.
    private func startPlayedOn() -> ClickPlayedOn? {
        guard let player else { return nil }
        let frame = player.position
        return ClickPlayedOn(
            frame: Double(frame), since: ProcessInfo.processInfo.systemUptime, songAt: frame)
    }
}
