import AudioEngine
import Foundation
import Metronome
import Observation
import PracticeVocabulary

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
        set { update { $0.level = newValue } }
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

    /// Moves the state by `transition`, set only if it changed: one that
    /// changes nothing, as a paused jump or a speed change with no click
    /// played on, redraws nothing that shows the click and tells the
    /// player nothing.
    private func update<Failure: Error>(
        _ transition: (inout SongClickState) throws(Failure) -> Void
    ) throws(Failure) {
        var next = state
        try transition(&next)
        if next != state { state = next }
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
        case .turnOn: update { $0.turnOn() }
        case .turnOff: update { $0.turnOff() }
        case .playOn: playWhilePaused()
        case .stopPlayingOn: update { $0.stopPlayingOn() }
        case .hold: update { $0.hold() }
        case .letGo: update { $0.letGo(songAt: songAt, at: Self.now) }
        }
    }

    /// The setup saved beside the song, read as it opens: as the person
    /// last left the click.
    func useSaved(_ saved: SongClickSetting) {
        update { $0.useSaved(saved) }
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
            try update { click throws(SongClickState.Refusal) in
                try click.playOn(songAt: songAt, at: Self.now)
            }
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
        update { $0.playPressed() }
    }

    /// Play, in the same change of the player's controls as the song
    /// starts: the click played on hands over to the song's own.
    func songPlays() {
        update { $0.songPlays() }
    }

    /// Play with a count-in, in the same change of the player's controls
    /// as the song starts: the click played on stops.
    func songCountedIn() {
        update { $0.songCountedIn() }
    }

    /// The player reports the click played on no longer heard, the
    /// song's own taking over: a click played on handing over is done.
    /// Told every time the position is read while playing, so it changes
    /// the state only when that ends a hand-over.
    func clickHandedOver() {
        update { $0.clickHandedOver() }
    }

    /// The input of Record, or of a run, couldn't start, before the song
    /// pauses again: a click played on before Play plays on again.
    func inputFailedToStart() {
        update { $0.inputFailedToStart(songAt: songAt, at: Self.now) }
    }

    /// The song paused: what Play began over a click played on is done.
    func songPaused() {
        update { $0.songPaused() }
    }

    /// The song moved while paused: a click played on starts again there.
    func songMoved() {
        guard !isSongPlaying(), player != nil else { return }
        update { $0.songMoved(to: songAt, at: Self.now) }
    }

    /// The speed changed from `old`: the click played on counts on at the
    /// new one from where it is.
    func followSpeed(from old: Double) {
        guard let player else { return }
        update { $0.speedChanged(from: old, at: Self.now, rate: player.sampleRate) }
    }

    /// The song frame the click heard is at, at `speed`, for the beat
    /// lights: the song's as it plays, or the click's played on while
    /// paused, and after Play until the song's own click takes over from
    /// it; nil while it is off or held.
    func frameHeard(atSpeed speed: Double) -> Int? {
        guard let player else { return nil }
        return state.frameHeard(
            songAt: player.position, isPlaying: isSongPlaying(), at: Self.now, speed: speed,
            rate: player.sampleRate)
    }
}
