import AVFoundation

/// Plays one sound file at a time, as a report's take or an imported
/// song's instrument is heard, and says when it plays to its end: starting
/// another stops the one before.
@MainActor
final class SoundFilePlayer: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    /// What to do when the sound playing plays to its end.
    private var ended: (@MainActor () -> Void)?

    /// Plays the file at `url`, stopping the sound before it; `ended` runs
    /// once it plays to its end, never once stopped. Throws when the file
    /// can't be read as sound.
    func play(_ url: URL, ended: @escaping @MainActor () -> Void) throws {
        stop()
        let player = try AVAudioPlayer(contentsOf: url)
        player.delegate = self
        player.play()
        self.player = player
        self.ended = ended
    }

    /// Stops the sound playing, if any.
    func stop() {
        player?.stop()
        player = nil
        ended = nil
    }

    /// Where the sound playing is, in seconds; 0 with none.
    var currentTime: TimeInterval { player?.currentTime ?? 0 }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finished = ObjectIdentifier(player)
        // The delegate isn't promised the main thread: the end is said there.
        Task { @MainActor in self.finished(finished) }
    }

    /// The player `finished` played to its end: said, if it is still the
    /// one this plays and no sound has started on it since.
    private func finished(_ finished: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == finished, !player.isPlaying else { return }
        let ended = self.ended
        self.player = nil
        self.ended = nil
        ended?()
    }
}
