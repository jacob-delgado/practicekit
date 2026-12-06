import AudioEngine
import Foundation

/// Recording the person playing along with the song, and the takes kept
/// beside it (#5).
extension PlayerModel {
    /// Starts recording (and playing, if paused) or stops and keeps the take.
    func toggleRecording() {
        guard let player else { return }
        if isRecording {
            finishRecording(player)
            return
        }
        do {
            try player.startRecording(
                channel: UserDefaults.standard.integer(forKey: AppSettings.recordingInput))
            isRecording = true
            recordingProblem = nil
            recordingPass = player.completedLoopPasses
            if !isPlaying { togglePlay() }
        } catch {
            recordingProblem =
                "Nothing to record from. Plug in your audio interface or choose an input in System Settings > Sound."
        }
    }

    /// Plays take `id` along with the song, or not.
    func setHeard(_ heard: Bool, take id: UUID) {
        attempt("Couldn't change the take") {
            try TakeFiles.setHeard(heard, for: id, in: song.folder)
        }
        loadTakes()
    }

    /// Deletes take `id`.
    func deleteTake(_ id: UUID) {
        attempt("Couldn't delete the take") { try TakeFiles.delete(id, in: song.folder) }
        loadTakes()
    }

    /// Does `change` to the takes, saying so with `failure` when it fails.
    private func attempt(_ failure: String, _ change: () throws -> Void) {
        do {
            try change()
            takeProblem = nil
        } catch {
            takeProblem = "\(failure): \(error.localizedDescription)"
        }
    }

    /// Reads the song's takes off the main actor and plays the heard ones
    /// along; takes already read keep their sound rather than read it
    /// again. A load asked for meanwhile lands instead of this one.
    func loadTakes() {
        guard let player else { return }
        takesLoad += 1
        let load = takesLoad
        let known = Dictionary(takes.map { ($0.take.id, $0.take) }) { first, _ in first }
        let folder = song.folder
        let rate = player.sampleRate
        Task {
            let loaded = await Task.detached(priority: .userInitiated) {
                TakeFiles.load(from: folder, sampleRate: rate, reusing: known)
            }.value
            guard load == takesLoad, self.player === player else { return }
            takes = loaded
            player.use(TakeList(loaded.filter(\.isHeard).map(\.take)))
        }
    }

    /// While recording, moves the input off its thread; a recording ends
    /// when the loop wraps (the take answers one pass) or playback stops.
    func followRecording(_ player: PracticePlayer) {
        guard isRecording else { return }
        player.drainRecording()
        if player.completedLoopPasses != recordingPass || !isPlaying {
            finishRecording(player)
        }
    }

    /// Keeps the take being recorded as the song is left, as if recording
    /// had been stopped there.
    func finishRecordingOnLeaving() {
        guard isRecording, let player else { return }
        finishRecording(player)
    }

    /// Stops recording at once, then converts and saves the take off the
    /// main actor and reads the takes again.
    private func finishRecording(_ player: PracticePlayer) {
        isRecording = false
        recordingPass = nil
        guard let recording = player.stopRecording() else { return }
        let folder = song.folder
        let rate = player.sampleRate
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try TakeFiles.save(recording.take(), in: folder, sampleRate: rate)
                }.value
                takeProblem = nil
            } catch {
                takeProblem = "Couldn't save the take: \(error.localizedDescription)"
            }
            loadTakes()
        }
    }

    /// Mutes the guitar part (Guitar & Other) for this play only and plays,
    /// for playing the part yourself through the rig.
    func playWithGuitarOff() {
        guard let player else { return }
        var muted = mix
        muted[.other].isMuted = true
        player.mix = muted
        guitarIsOff = true
        if !isPlaying { togglePlay() }
    }

    /// Brings the guitar part back: the song's own mix.
    func bringGuitarBack() {
        player?.mix = mix
        guitarIsOff = false
    }

    /// "Take 2, from 0:12 at 75%".
    func describe(_ kept: TakeFiles.Kept, number: Int) -> String {
        let from = WaveformView.clock(
            Double(kept.take.sourceStart) / max(1, player?.sampleRate ?? 1))
        let speed = Int((kept.take.speed * 100).rounded())
        return "Take \(number), from \(from)" + (speed == 100 ? "" : " at \(speed)%")
    }
}
