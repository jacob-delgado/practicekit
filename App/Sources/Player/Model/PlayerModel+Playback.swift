import AudioEngine
import Foundation

/// Play and Pause, only by the playback's transitions.
extension PlayerModel {
    /// Play or Pause, unless something plays instead (``playInstead``).
    func togglePlay() {
        if let playInstead {
            playInstead()
            return
        }
        if isPlaying { pause() } else { play() }
    }

    /// Plays the song from where it is, if paused, whatever Play does
    /// instead: an armed take starts its run, a song played to its end
    /// starts again, and a loop played its times plays the loop again.
    func play() {
        play(orFromSeconds: nil)
    }

    /// Plays the song from `seconds` into it, if paused, the jump and Play
    /// one change of the player's controls, as a setlist starts a song
    /// again; an armed take starts its run instead, as at Play.
    func play(fromSeconds seconds: Double) {
        play(orFromSeconds: seconds)
    }

    private func play(orFromSeconds seconds: Double?) {
        guard let player else { return }
        let outcome: SongPlayback.PlayOutcome
        do {
            outcome = try changePlayback { playback throws(Refusal) in
                try playback.play(after: player.halt)
            }
        } catch {
            return Self.nothingToDo(error)
        }
        switch outcome {
        case .play(let start):
            if let seconds {
                startPlaying(player, fromSeconds: seconds)
            } else {
                startPlaying(player, from: start)
            }
        // As Record does, which alone starts the run.
        case .startTheRun: toggleRecording()
        }
    }

    /// Pauses, if playing: a take being recorded ends there and is kept.
    /// The run's, paused in its count-in, isn't made and waits armed again.
    func pause() {
        let countingIn = player?.isCountingIn == true
        let ending: SongPlayback.TakeEnding
        do {
            ending = try changePlayback { playback throws(Refusal) in
                try countingIn ? playback.pauseCountingIn() : playback.pause()
            }
        } catch {
            return Self.nothingToDo(error)
        }
        player?.pause()
        guard let player else { return }
        switch ending {
        case .noTake: break
        case .takeEnds: keepTake(from: player)
        // None of the song was heard to keep.
        case .takeUnmade: _ = player.stopRecording()
        }
    }

    /// The song starts playing on its found beats: a metronome beside it
    /// hands over (``onPlaysOnItsBeats``).
    func playsOnItsBeats() {
        if hasBeats { onPlaysOnItsBeats?() }
    }

    /// What a change of the playback its mode doesn't take needs: nothing
    /// where it can be asked so, as Pause of a song paused already, a run
    /// marked with no take of it, or the microphone answering for a run no
    /// longer arming. The callers rule out the rest, so one is a mistake.
    static func nothingToDo(_ refusal: Refusal) {
        switch refusal {
        case .alreadyPaused, .notTheRun, .notArming: break
        case .alreadyPlaying, .runArmed, .recording, .runNotArmed, .notRecording:
            Mistake.report("The song's playback refused what its caller ruled out: \(refusal)")
        }
    }
}
